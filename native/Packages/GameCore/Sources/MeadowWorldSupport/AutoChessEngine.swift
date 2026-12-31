import Foundation
import ClassroomGameCore

/// Deterministic pure-logic engine for the Auto-Chess classroom mode.
/// Completely decoupled from `MeadowCampaignSave` and UI frameworks.
public struct AutoChessEngine: Codable, Equatable {
    public private(set) var state: AutoChessState

    public init(state: AutoChessState) {
        self.state = state
    }

    // MARK: - Deterministic RNG (SplitMix64)

    @discardableResult
    private mutating func nextRandom() -> UInt64 {
        state.rngState &+= 0x9E37_79B9_7F4A_7C15
        var z = state.rngState
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    private mutating func nextInt(_ upperBound: Int) -> Int {
        guard upperBound > 1 else { return 0 }
        return Int(nextRandom() % UInt64(upperBound))
    }

    private mutating func nextDeterministicUUID() -> UUID {
        var hi = nextRandom().bigEndian
        var lo = nextRandom().bigEndian
        var bytes = (UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
                     UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0))
        withUnsafeMutableBytes(of: &bytes) { ptr in
            withUnsafeBytes(of: &hi) { ptr.baseAddress!.copyMemory(from: $0.baseAddress!, byteCount: 8) }
            withUnsafeBytes(of: &lo) { ptr.baseAddress!.advanced(by: 8).copyMemory(from: $0.baseAddress!, byteCount: 8) }
        }
        return UUID(uuid: bytes)
    }

    // MARK: - Campaign Creation

    public static func newCampaign(
        config: AutoChessConfig,
        students: [AutoChessStudentSetup],
        catalog: GameCatalog,
        now: Date = Date()
    ) throws -> AutoChessEngine {
        guard !students.isEmpty else {
            throw GameError("至少需要 1 名学生才能开始自走棋闯关。")
        }
        guard students.count <= 6 else {
            throw GameError("单场自走棋最多支持 6 名学生。")
        }
        var seenIDs = Set<String>()
        let maxTeam = config.mode.teamCount
        var heroes: [AutoChessHero] = []
        for s in students {
            let trimmedName = s.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else {
                throw GameError("学生姓名不能为空。")
            }
            guard seenIDs.insert(s.id).inserted else {
                throw GameError("学生编号重复：\(s.id)")
            }
            _ = try catalog.playerClass(s.classID)
            let clampedTeam = config.mode.isTeamMode ? min(maxTeam - 1, max(0, s.teamIndex)) : 0
            heroes.append(AutoChessHero(
                id: s.id,
                name: String(trimmedName.prefix(24)),
                classID: s.classID,
                appearance: s.appearance,
                teamIndex: clampedTeam
            ))
        }

        let initialState = AutoChessState(
            createdAt: now,
            updatedAt: now,
            config: config,
            currentStage: 1,
            clearedStages: 0,
            heroes: heroes,
            rngState: config.seed
        )
        var engine = AutoChessEngine(state: initialState)
        // Record baseline high-water marks so only genuine upgrades fire events later.
        for t in engine.activeTeamIndices {
            var map: [AutoChessFaction: AutoChessSynergyTier] = [:]
            for s in engine.activeSynergies(forTeam: t) {
                map[s.faction] = s.tier
            }
            engine.state.teamSynergyHighWater[t] = map
        }
        engine.ensureMapBoard(now: now)
        return engine
    }

    // MARK: - Adaptive Pacing & Compensation

    /// Per-student expected answer baseline `B = max(12, round(T / max(1, N)))`.
    public var perStudentBase: Int {
        let n = max(1, state.heroes.count)
        return max(12, Int((Double(state.config.targetScore) / Double(n)).rounded()))
    }

    /// XP thresholds for stars 1...5 (index 0 = 0, index 1 = 2★, ..., index 4 = 5★).
    public var starThresholds: [Int] {
        let b = Double(perStudentBase)
        let t2 = max(1, Int((b * 0.14).rounded()))
        let t3 = max(t2 + 1, Int((b * 0.35).rounded()))
        let t4 = max(t3 + 1, Int((b * 0.62).rounded()))
        let t5 = max(t4 + 1, Int((b * 0.95).rounded()))
        return [0, t2, t3, t4, t5]
    }

    /// XP interval per神化共鸣 (+1 resonance) after reaching 5★.
    public var resonanceStep: Int {
        max(3, Int((Double(perStudentBase) * 0.10).rounded()))
    }

    /// Number of answer triggers required per automatic minion egg drop.
    public var eggInterval: Int {
        max(3, Int((Double(perStudentBase) / 10.0).rounded()))
    }

    /// Active team indices present in this match (always `[0]` in soloTarget mode).
    public var activeTeamIndices: [Int] {
        if !state.config.mode.isTeamMode { return [0] }
        let present = Set(state.heroes.map(\.teamIndex))
        return present.sorted()
    }

    /// Compensation multiplier `M / k` for smaller teams so 1v2 or 2v3 remains balanced.
    public func teamCompensationRatio(for teamIndex: Int) -> Double {
        guard state.config.mode.isTeamMode else { return 1.0 }
        let counts = Dictionary(grouping: state.heroes, by: \.teamIndex).mapValues(\.count)
        guard let maxCount = counts.values.max(), maxCount > 0 else { return 1.0 }
        let teamSize = max(1, counts[teamIndex] ?? maxCount)
        return Double(maxCount) / Double(teamSize)
    }

    // MARK: - Faction, Formation & Synergies

    public static func faction(forClass classID: String) -> AutoChessFaction {
        for faction in AutoChessFaction.allCases {
            if faction.heroClasses.contains(classID) { return faction }
        }
        return .beast
    }

    public static func faction(forMinion species: String) -> AutoChessFaction {
        for faction in AutoChessFaction.allCases {
            if faction.allMinionSpecies.contains(species) { return faction }
        }
        return .beast
    }

    public static func minionTier(for species: String) -> Int {
        for faction in AutoChessFaction.allCases {
            let t = faction.minionTiers
            if t.t1.contains(species) { return 1 }
            if t.t2.contains(species) { return 2 }
            if t.t3.contains(species) { return 3 }
        }
        return 1
    }

    private struct CombatKinematics {
        let moveSpeed: Double
        let attackRange: Double
        let hpMult: Double
        let armorMitigation: Double
        let engagedAttackMult: Double
        let roleSpeedBonus: Double
    }

    public static func formationRow(forClass classID: String) -> AutoChessFormationRow {
        switch classID {
        case "guardian", "paladin", "dragonKnight", "valkyrie", "adventurer":
            return .front
        case "spellblade", "scout", "bard":
            return .mid
        default:
            return .back
        }
    }

    /// True for close-quarters hero classes that must physically advance into contact before attacking.
    public static func isMelee(classID: String) -> Bool {
        switch classID {
        case "guardian", "paladin", "dragonKnight", "valkyrie", "adventurer", "spellblade":
            return true
        default:
            return false
        }
    }

    public static func formationRow(forMinion species: String) -> AutoChessFormationRow {
        switch species {
        case "stoneGuardian", "runeKnight", "crystalGolem", "caveTroll",
             "thornTreant", "mushroomKing",
             "slime", "wolf", "bubbleCrab", "frostAlphaWolf":
            return .front
        case "goblinArcher", "goblinShaman", "shadowOwl", "frostPhoenix", "eclipseBehemoth":
            return .back
        default:
            // Mid row holds agile melee skirmishers (hopShroom, brambleSprite) and mid-range attackers.
            return .mid
        }
    }

    /// True for close-quarters monster species (`attack.range == 0` in catalog).
    public static func isMelee(minionSpecies species: String) -> Bool {
        switch species {
        case "stoneGuardian", "runeKnight", "crystalGolem", "caveTroll",
             "thornTreant", "mushroomKing",
             "slime", "wolf", "bubbleCrab", "frostAlphaWolf",
             "hopShroom", "brambleSprite":
            return true
        default:
            return false
        }
    }

    private static func combatKinematics(forClass classID: String) -> CombatKinematics {
        switch classID {
        case "guardian", "paladin":
            return CombatKinematics(moveSpeed: 0.24, attackRange: 0.11, hpMult: 1.24, armorMitigation: 0.16, engagedAttackMult: 1.22, roleSpeedBonus: 0.0)
        case "dragonKnight", "valkyrie", "adventurer":
            return CombatKinematics(moveSpeed: 0.30, attackRange: 0.12, hpMult: 1.18, armorMitigation: 0.13, engagedAttackMult: 1.24, roleSpeedBonus: 0.04)
        case "spellblade":
            return CombatKinematics(moveSpeed: 0.36, attackRange: 0.12, hpMult: 1.10, armorMitigation: 0.07, engagedAttackMult: 1.26, roleSpeedBonus: 0.08)
        case "scout", "bard":
            return CombatKinematics(moveSpeed: 0.24, attackRange: 0.62, hpMult: 1.00, armorMitigation: 0.0, engagedAttackMult: 1.0, roleSpeedBonus: 0.08)
        default:
            return CombatKinematics(moveSpeed: 0.20, attackRange: 0.80, hpMult: 0.88, armorMitigation: 0.0, engagedAttackMult: 1.0, roleSpeedBonus: 0.0)
        }
    }

    private static func combatKinematics(forMinion species: String) -> CombatKinematics {
        switch species {
        case "stoneGuardian", "runeKnight", "crystalGolem", "caveTroll", "thornTreant", "mushroomKing":
            return CombatKinematics(moveSpeed: 0.22, attackRange: 0.11, hpMult: 1.22, armorMitigation: 0.15, engagedAttackMult: 1.22, roleSpeedBonus: 0.0)
        case "wolf", "frostAlphaWolf":
            return CombatKinematics(moveSpeed: 0.34, attackRange: 0.11, hpMult: 1.14, armorMitigation: 0.10, engagedAttackMult: 1.24, roleSpeedBonus: 0.08)
        case "slime", "bubbleCrab":
            return CombatKinematics(moveSpeed: 0.26, attackRange: 0.11, hpMult: 1.15, armorMitigation: 0.11, engagedAttackMult: 1.20, roleSpeedBonus: 0.0)
        case "hopShroom", "brambleSprite":
            return CombatKinematics(moveSpeed: 0.33, attackRange: 0.11, hpMult: 1.08, armorMitigation: 0.06, engagedAttackMult: 1.25, roleSpeedBonus: 0.06)
        case "acornBandit", "stingWasp", "emberLizard", "goblinWarlord", "ruinDragon":
            return CombatKinematics(moveSpeed: 0.23, attackRange: 0.62, hpMult: 1.00, armorMitigation: 0.0, engagedAttackMult: 1.0, roleSpeedBonus: 0.06)
        default:
            return CombatKinematics(moveSpeed: 0.19, attackRange: 0.80, hpMult: 0.88, armorMitigation: 0.0, engagedAttackMult: 1.0, roleSpeedBonus: 0.0)
        }
    }

    public func visibleMinions(for hero: AutoChessHero) -> [AutoChessMinion] {
        let limit = state.config.mode.teamCount >= 3 ? 2 : 3
        return hero.visibleMinions(limit: limit)
    }

    public func activeSynergies(forTeam teamIndex: Int) -> [AutoChessSynergySnapshot] {
        let effectiveTeam = state.config.mode.isTeamMode ? teamIndex : 0
        let teamHeroes = state.config.mode.isTeamMode
            ? state.heroes.filter { $0.teamIndex == effectiveTeam }
            : state.heroes

        var counts: [AutoChessFaction: Int] = [:]
        for faction in AutoChessFaction.allCases { counts[faction] = 0 }
        for hero in teamHeroes {
            counts[Self.faction(forClass: hero.classID), default: 0] += 1
            for minion in hero.minions {
                counts[minion.faction, default: 0] += 1
            }
        }

        // Convert accumulated synergy charges into virtual units on the leading faction.
        let charges = state.teamSynergyCharges[effectiveTeam, default: 0]
        let virtualBonus = charges / 3
        let leadingFaction = AutoChessFaction.allCases.max {
            let lhs = counts[$0, default: 0]
            let rhs = counts[$1, default: 0]
            if lhs != rhs { return lhs < rhs }
            return $0.rawValue > $1.rawValue
        }

        let snapshots = AutoChessFaction.allCases.map { faction -> AutoChessSynergySnapshot in
            let base = counts[faction, default: 0]
            let bonus = (faction == leadingFaction) ? virtualBonus : 0
            let total = base + bonus
            let tier = AutoChessSynergyTier.forCount(total)
            return AutoChessSynergySnapshot(
                faction: faction,
                unitCount: base,
                virtualBonus: bonus,
                totalCount: total,
                tier: tier,
                summary: Self.synergyDescription(faction: faction, tier: tier)
            )
        }

        return snapshots.sorted {
            if $0.tier != $1.tier { return $0.tier > $1.tier }
            if $0.totalCount != $1.totalCount { return $0.totalCount > $1.totalCount }
            return $0.faction.rawValue < $1.faction.rawValue
        }
    }

    public static func synergyDescription(faction: AutoChessFaction, tier: AutoChessSynergyTier) -> String {
        guard tier > .none else { return "\(faction.icon)\(faction.title) 未激活" }
        switch (faction, tier) {
        case (.forest, .bronze): return "每3秒回血5%"
        case (.forest, .silver): return "回血10%+反伤15%"
        case (.forest, .gold): return "回血16%+藤蔓缠绕"
        case (.forest, .prismatic): return "生命翻倍+死亡绽放治疗"
        case (.beast, .bronze): return "全军攻速+18%"
        case (.beast, .silver): return "攻速+35%+普攻吸血"
        case (.beast, .gold): return "攻速+60%+冲锋暴击"
        case (.beast, .prismatic): return "狂暴化+击杀刷新冲锋"
        case (.flame, .bronze): return "普攻附带灼烧"
        case (.flame, .silver): return "攻击溅射范围爆炸"
        case (.flame, .gold): return "每3击降陨石雨"
        case (.flame, .prismatic): return "全屏龙息+破盾伤害+50%"
        case (.bastion, .bronze): return "开局全体18%护盾"
        case (.bastion, .silver): return "护盾32%+受击震退"
        case (.bastion, .gold): return "护盾50%+免控霸体"
        case (.bastion, .prismatic): return "黄金圣盾+反震真伤"
        case (.astral, .bronze): return "答题大招伤害+20%"
        case (.astral, .silver): return "主英雄大招35%双发"
        case (.astral, .gold): return "开局全员+1大招电池"
        case (.astral, .prismatic): return "技能连发+必暴击"
        default: return ""
        }
    }

    // MARK: - Equipment, Sets & Combat Stats

    /// 5-tier equipment ranking: common(1) < rare(2) < epic(3) < legendary(4) < astral(5).
    public static func equipmentTierRank(_ itemID: String, catalog: GameCatalog) -> Int {
        switch itemID {
        case "astralCodex", "astralArmor", "astralCharm", "astralGreatbow":
            return 5
        default:
            let def = try? catalog.item(itemID)
            let rarity = ItemRarity.of(itemID, item: def)
            return rarity.rawValue + 1
        }
    }

    public static func activeSets(for hero: AutoChessHero, catalog: GameCatalog) -> [(set: SetDefinition, count: Int)] {
        let worn = Set(hero.equipped.values)
        return catalog.sets.compactMap { setDef in
            let count = setDef.items.filter { worn.contains($0) }.count
            return count >= 2 ? (setDef, count) : nil
        }
    }

    public func heroCombatStats(
        for hero: AutoChessHero,
        synergies: [AutoChessSynergySnapshot]? = nil,
        catalog: GameCatalog,
        awakenAll: Bool = false
    ) -> AutoChessHeroCombatStats {
        let baseClass = (try? catalog.playerClass(hero.classID))
        let baseHP = baseClass?.attributes.maximumHealth ?? 16
        let baseDamage = max(3, (baseClass?.attributes.damage ?? 2) + 4)

        let effectiveStar = awakenAll ? 5 : hero.star
        let starMultipliers = [1.00, 1.35, 1.80, 2.35, 3.00]
        let starMult = starMultipliers[min(4, max(0, effectiveStar - 1))]
        let resonanceMult = 1.0 + Double(hero.resonance) * 0.08

        var itemHP = 0
        var itemDamage = 0
        var weaponDiceBonus = 0
        for (slot, itemID) in hero.equipped {
            if let def = try? catalog.item(itemID) {
                itemHP += def.attributes.maximumHealth
                itemDamage += def.attributes.damage
                if slot == .weapon, let attack = def.attack {
                    weaponDiceBonus += (attack.dice.count * (attack.dice.sides + 1)) / 2 + attack.dice.flat
                }
            }
        }

        let activeSets = Self.activeSets(for: hero, catalog: catalog)
        for pair in activeSets {
            itemHP += pair.set.twoPieces.maximumHealth
            itemDamage += pair.set.twoPieces.damage
            if pair.count >= 3 {
                itemHP += pair.set.threePieces.maximumHealth
                itemDamage += pair.set.threePieces.damage
            }
        }

        let weaponForge = hero.forgeLevels[.weapon, default: 0] * 2
        let armorForge = hero.forgeLevels[.armor, default: 0] * 4
        let accessoryForge = hero.forgeLevels[.accessory, default: 0]

        let teamSyn = synergies ?? activeSynergies(forTeam: hero.teamIndex)
        let forestTier = teamSyn.first { $0.faction == .forest }?.tier ?? .none
        let bastionTier = teamSyn.first { $0.faction == .bastion }?.tier ?? .none

        let row = Self.formationRow(forClass: hero.classID)
        let melee = Self.isMelee(classID: hero.classID)
        let kin = Self.combatKinematics(forClass: hero.classID)

        var maxHP = Int(((Double(baseHP) * starMult + Double(itemHP) + Double(armorForge)) * resonanceMult * kin.hpMult).rounded())
        if forestTier == .prismatic { maxHP *= 2 }

        let attack = max(1, Int(((Double(baseDamage + weaponDiceBonus + itemDamage) * starMult + Double(weaponForge)) * resonanceMult).rounded()))

        let shieldPercent: Double
        switch bastionTier {
        case .bronze: shieldPercent = 0.18
        case .silver: shieldPercent = 0.32
        case .gold: shieldPercent = 0.50
        case .prismatic: shieldPercent = 0.65
        case .none: shieldPercent = 0.0
        }
        let blessings = state.teamBlessings[hero.teamIndex, default: []]
        let blessingShieldBonus = blessings.contains(.silverShield) ? 0.15 : 0.0
        let startShield = Int((Double(maxHP) * (shieldPercent + blessingShieldBonus)).rounded())

        let baseBreak = max(2, attack / 2 + accessoryForge + effectiveStar * 2)
        let shieldBreakPower = melee ? max(2, Int((Double(baseBreak) * 1.20).rounded())) : baseBreak

        return AutoChessHeroCombatStats(
            maxHP: max(10, maxHP),
            attack: attack,
            shieldBreakPower: shieldBreakPower,
            startShield: startShield,
            activeSetIDs: activeSets.map(\.set.id),
            row: row,
            isMelee: melee,
            moveSpeed: kin.moveSpeed,
            attackRange: kin.attackRange,
            armorMitigation: kin.armorMitigation,
            engagedAttackMultiplier: kin.engagedAttackMult,
            roleSpeedBonus: kin.roleSpeedBonus
        )
    }

    public func minionCombatStats(
        for minion: AutoChessMinion,
        catalog: GameCatalog
    ) -> AutoChessMinionCombatStats {
        let monster = try? catalog.monster(minion.species)
        let rawHP = max(8, monster?.attributes.maximumHealth ?? (8 + minion.tier * 6))
        let rawAtk = max(2, ((monster?.attack.dice.sides ?? 6) + 1) / 2 + (monster?.attributes.damage ?? minion.tier))
        let row = Self.formationRow(forMinion: minion.species)
        let melee = Self.isMelee(minionSpecies: minion.species)
        let kin = Self.combatKinematics(forMinion: minion.species)

        let starMult: Double
        switch minion.star {
        case 1: starMult = 1.0
        case 2: starMult = 2.2
        default: starMult = 4.8
        }
        let enhanceMult = 1.0 + Double(minion.enhanceLevel) * 0.18

        let maxHP = max(8, Int((Double(rawHP) * starMult * enhanceMult * kin.hpMult).rounded()))
        let attack = max(2, Int((Double(rawAtk) * starMult * enhanceMult).rounded()))
        let baseBreak = max(1, attack / 2)
        let shieldBreakPower = melee ? max(2, Int((Double(baseBreak) * 1.20).rounded())) : baseBreak
        return AutoChessMinionCombatStats(
            maxHP: maxHP,
            attack: attack,
            shieldBreakPower: shieldBreakPower,
            row: row,
            isMelee: melee,
            moveSpeed: kin.moveSpeed,
            attackRange: kin.attackRange,
            armorMitigation: kin.armorMitigation,
            engagedAttackMultiplier: kin.engagedAttackMult,
            roleSpeedBonus: kin.roleSpeedBonus
        )
    }

    // MARK: - Smart Gravity Draft & Automatic 3-to-1 Merge

    /// Drafts a minion species using 50% pair/merge gravity, 35% top-faction clustering, 15% rare surprise.
    public mutating func draftMinionSpecies(for studentID: String) -> String {
        guard let hero = state.heroes.first(where: { $0.id == studentID }) else {
            return "slime"
        }
        let stage = state.currentStage
        let roll = nextInt(100)

        // 50% 听牌合成引力
        if roll < 50 {
            let candidates = hero.minions.filter { $0.star < 3 }
            if !candidates.isEmpty {
                var grouped: [String: (star: Int, count: Int)] = [:]
                for m in candidates {
                    let key = "\(m.species)|\(m.star)"
                    let existing = grouped[key]?.count ?? 0
                    grouped[key] = (m.star, existing + 1)
                }
                let pairs = grouped.filter { $0.value.count >= 2 }
                if let bestPair = pairs.max(by: { $0.value.star < $1.value.star }) {
                    return String(bestPair.key.split(separator: "|")[0])
                }
                let sortedSingles = candidates.sorted {
                    if $0.star != $1.star { return $0.star > $1.star }
                    return $0.tier > $1.tier
                }
                return sortedSingles[0].species
            }
        }

        // 35% 阵营聚类引力 (plus fallback when no mergeable minions exist)
        if roll < 85 {
            let topFactions = Array(activeSynergies(forTeam: hero.teamIndex).prefix(2)).map(\.faction)
            let pickedFaction = topFactions.count >= 2 && nextInt(100) < 30 ? topFactions[1] : (topFactions.first ?? .beast)
            let pool = unlockedSpecies(for: pickedFaction, stage: stage)
            return pool[nextInt(pool.count)]
        }

        // 15% 稀有惊喜引力
        let topFactions = Set(activeSynergies(forTeam: hero.teamIndex).prefix(2).map(\.faction))
        let preferTop = nextInt(100) < 60
        let factionPool: [AutoChessFaction] = preferTop && !topFactions.isEmpty
            ? Array(topFactions)
            : AutoChessFaction.allCases
        let pickedFaction = factionPool[nextInt(factionPool.count)]
        let tiers = pickedFaction.minionTiers
        let rarePool = stage >= 4 ? (tiers.t2 + tiers.t3) : tiers.t2
        return rarePool[nextInt(rarePool.count)]
    }

    private func unlockedSpecies(for faction: AutoChessFaction, stage: Int) -> [String] {
        let t = faction.minionTiers
        if stage <= 2 {
            return t.t1 + t.t1 + t.t2
        } else if stage <= 5 {
            return t.t1 + t.t2 + t.t3
        } else {
            return t.t1 + t.t2 + t.t3 + t.t3
        }
    }

    /// Grants a minion to `studentID`, automatically running cascading 3-to-1 merges or full-slot overflow conversion.
    @discardableResult
    public mutating func grantMinion(
        to studentID: String,
        species: String,
        star initialStar: Int = 1,
        replaceWeakerIfHigher: Bool = false
    ) -> [AutoChessPrepEvent] {
        guard let heroIdx = state.heroes.firstIndex(where: { $0.id == studentID }) else { return [] }
        var hero = state.heroes[heroIdx]
        let faction = Self.faction(forMinion: species)
        let tier = Self.minionTier(for: species)
        var currentStar = min(3, max(1, initialStar))
        var currentEnhance = 0
        var events: [AutoChessPrepEvent] = []
        var didMerge = false

        // 1. Check cascading 3-to-1 merges BEFORE checking the 3-slot cap.
        while currentStar < 3 {
            let matchingIndices = hero.minions.indices.filter {
                hero.minions[$0].species == species && hero.minions[$0].star == currentStar
            }
            guard matchingIndices.count >= 2 else { break }
            let removeTwo = Array(matchingIndices.prefix(2)).sorted(by: >)
            for idx in removeTwo {
                currentEnhance = max(currentEnhance, hero.minions[idx].enhanceLevel)
                hero.minions.remove(at: idx)
            }
            currentStar += 1
            didMerge = true
        }

        if didMerge {
            let merged = AutoChessMinion(
                id: nextDeterministicUUID(),
                ownerID: hero.id,
                species: species,
                faction: faction,
                tier: tier,
                star: currentStar,
                enhanceLevel: currentEnhance
            )
            hero.minions.append(merged)
            let mergedIdx = max(0, hero.minions.count - 1)
            events.append(AutoChessPrepEvent(
                id: nextDeterministicUUID(),
                phase: .evolve,
                studentID: hero.id,
                teamIndex: hero.teamIndex,
                kind: .minionMerged,
                summary: "\(hero.name) 合成 \(currentStar)★ \(species)",
                species: species,
                star: currentStar,
                minionIndex: mergedIdx
            ))
        } else if hero.minions.count < 3 {
            let newMinion = AutoChessMinion(
                id: nextDeterministicUUID(),
                ownerID: hero.id,
                species: species,
                faction: faction,
                tier: tier,
                star: currentStar,
                enhanceLevel: 0
            )
            hero.minions.append(newMinion)
            let newIdx = max(0, hero.minions.count - 1)
            events.append(AutoChessPrepEvent(
                id: nextDeterministicUUID(),
                phase: .drop,
                studentID: hero.id,
                teamIndex: hero.teamIndex,
                kind: .minionDropped,
                summary: "\(hero.name) 获得 \(currentStar)★ \(species)",
                species: species,
                star: currentStar,
                minionIndex: newIdx
            ))
        } else if replaceWeakerIfHigher,
                  let weakestIdx = hero.minions.indices.min(by: { hero.minions[$0].powerRank < hero.minions[$1].powerRank }),
                  currentStar > hero.minions[weakestIdx].star {
            let displaced = hero.minions[weakestIdx]
            hero.minions[weakestIdx] = AutoChessMinion(
                id: nextDeterministicUUID(),
                ownerID: hero.id,
                species: species,
                faction: faction,
                tier: tier,
                star: currentStar,
                enhanceLevel: displaced.enhanceLevel
            )
            let effectiveTeam = state.config.mode.isTeamMode ? hero.teamIndex : 0
            state.teamSynergyCharges[effectiveTeam, default: 0] += displaced.star
            hero.forgeLevels[.weapon, default: 0] += 1
            events.append(AutoChessPrepEvent(
                id: nextDeterministicUUID(),
                phase: .drop,
                studentID: hero.id,
                teamIndex: hero.teamIndex,
                kind: .minionDropped,
                summary: "\(hero.name) 获得 \(currentStar)★ \(species)",
                species: species,
                star: currentStar,
                minionIndex: weakestIdx
            ))
        } else {
            // 3 slots full and no 3-to-1 merge possible: overflow conversion.
            if let sameFactionIdx = hero.minions.indices
                .filter({ hero.minions[$0].faction == faction })
                .min(by: {
                    if hero.minions[$0].star != hero.minions[$1].star {
                        return hero.minions[$0].star < hero.minions[$1].star
                    }
                    return hero.minions[$0].enhanceLevel < hero.minions[$1].enhanceLevel
                }) {
                hero.minions[sameFactionIdx].enhanceLevel += currentStar
                let target = hero.minions[sameFactionIdx]
                events.append(AutoChessPrepEvent(
                    id: nextDeterministicUUID(),
                    phase: .evolve,
                    studentID: hero.id,
                    teamIndex: hero.teamIndex,
                    kind: .minionEnhanced,
                    summary: "\(hero.name) \(target.species) +\(target.enhanceLevel)",
                    species: target.species,
                    star: target.star,
                    minionIndex: sameFactionIdx,
                    amount: target.enhanceLevel
                ))
            } else {
                let effectiveTeam = state.config.mode.isTeamMode ? hero.teamIndex : 0
                state.teamSynergyCharges[effectiveTeam, default: 0] += 1
                hero.forgeLevels[.weapon, default: 0] += 1
                events.append(AutoChessPrepEvent(
                    id: nextDeterministicUUID(),
                    phase: .gearAndSynergy,
                    studentID: hero.id,
                    teamIndex: hero.teamIndex,
                    kind: .overflowForgeAndSynergy,
                    summary: "\(hero.name) 武器锻造 +\(hero.forgeLevels[.weapon, default: 0])",
                    itemID: hero.equipped[.weapon],
                    slot: .weapon,
                    amount: hero.forgeLevels[.weapon, default: 0]
                ))
            }
        }

        state.heroes[heroIdx] = hero
        state.pendingPrepQueue.append(contentsOf: events)
        events.append(contentsOf: checkAndRecordSynergyUpgrades(teamIndex: hero.teamIndex))
        return events
    }

    // MARK: - Auto-Equip & Infinite Forging

    @discardableResult
    public mutating func equipOrForge(
        studentID: String,
        itemID: String,
        catalog: GameCatalog
    ) throws -> [AutoChessPrepEvent] {
        guard let heroIdx = state.heroes.firstIndex(where: { $0.id == studentID }) else {
            throw GameError("找不到学生：\(studentID)")
        }
        let itemDef = try catalog.item(itemID)
        guard itemDef.kind == .equipment, let slot = itemDef.slot else {
            throw GameError("该物品不是可穿戴装备：\(itemID)")
        }

        var hero = state.heroes[heroIdx]
        var events: [AutoChessPrepEvent] = []
        let incomingRank = Self.equipmentTierRank(itemID, catalog: catalog)

        if let currentID = hero.equipped[slot] {
            let currentRank = Self.equipmentTierRank(currentID, catalog: catalog)
            let shouldReplace: Bool
            if incomingRank != currentRank {
                shouldReplace = incomingRank > currentRank
            } else {
                shouldReplace = classFitScore(item: itemDef, hero: hero, catalog: catalog)
                    > classFitScore(item: (try? catalog.item(currentID)) ?? itemDef, hero: hero, catalog: catalog)
            }

            if shouldReplace {
                let oldSets = Set(Self.activeSets(for: hero, catalog: catalog).map { "\($0.set.id):\($0.count)" })
                hero.equipped[slot] = itemID
                hero.forgeLevels[slot, default: 0] += 1
                events.append(AutoChessPrepEvent(
                    id: nextDeterministicUUID(),
                    phase: .gearAndSynergy,
                    studentID: hero.id,
                    teamIndex: hero.teamIndex,
                    kind: .gearEquipped,
                    summary: "\(hero.name) · \(itemDef.name)",
                    itemID: itemID,
                    slot: slot,
                    amount: hero.forgeLevels[slot, default: 0]
                ))
                let newSets = Self.activeSets(for: hero, catalog: catalog)
                for pair in newSets where !oldSets.contains("\(pair.set.id):\(pair.count)") {
                    events.append(AutoChessPrepEvent(
                        id: nextDeterministicUUID(),
                        phase: .gearAndSynergy,
                        studentID: hero.id,
                        teamIndex: hero.teamIndex,
                        kind: .setActivated,
                        summary: "\(pair.set.name) (\(pair.count)件)",
                        amount: pair.count
                    ))
                }
            } else {
                hero.forgeLevels[slot, default: 0] += 1
                events.append(AutoChessPrepEvent(
                    id: nextDeterministicUUID(),
                    phase: .gearAndSynergy,
                    studentID: hero.id,
                    teamIndex: hero.teamIndex,
                    kind: .gearForged,
                    summary: "\(hero.name) · \(itemDef.name) +\(hero.forgeLevels[slot, default: 0])",
                    itemID: itemID,
                    slot: slot,
                    amount: hero.forgeLevels[slot, default: 0]
                ))
            }
        } else {
            hero.equipped[slot] = itemID
            events.append(AutoChessPrepEvent(
                id: nextDeterministicUUID(),
                phase: .gearAndSynergy,
                studentID: hero.id,
                teamIndex: hero.teamIndex,
                kind: .gearEquipped,
                summary: "\(hero.name) · \(itemDef.name)",
                itemID: itemID,
                slot: slot,
                amount: hero.forgeLevels[slot, default: 0]
            ))
            for pair in Self.activeSets(for: hero, catalog: catalog) {
                events.append(AutoChessPrepEvent(
                    id: nextDeterministicUUID(),
                    phase: .gearAndSynergy,
                    studentID: hero.id,
                    teamIndex: hero.teamIndex,
                    kind: .setActivated,
                    summary: "\(pair.set.name) (\(pair.count)件)",
                    amount: pair.count
                ))
            }
        }

        state.heroes[heroIdx] = hero
        state.pendingPrepQueue.append(contentsOf: events)
        return events
    }

    private func classFitScore(item: ItemDefinition, hero: AutoChessHero, catalog: GameCatalog) -> Int {
        var score = 0
        if let setID = item.setID {
            let othersEquipped = hero.equipped.values.contains { id in
                (try? catalog.item(id).setID) == setID
            }
            if othersEquipped { score += 10 }
        }
        let row = Self.formationRow(forClass: hero.classID)
        switch row {
        case .front:
            score += item.attributes.maximumHealth / 2 + item.attributes.damage
        case .mid:
            score += item.attributes.damage * 2 + item.attributes.maximumHealth / 3
        case .back:
            score += (item.attack?.range ?? 0) * 2 + item.attributes.range * 2 + item.attributes.damage * 2
        }
        return score
    }

    private func slotTitle(_ slot: ItemSlot) -> String {
        switch slot {
        case .weapon: return "武器"
        case .armor: return "防具"
        case .accessory: return "饰品"
        }
    }

    // MARK: - Answers, Star Evolution & Mini-Game Ingestion

    @discardableResult
    public mutating func recordAnswer(
        studentID: String,
        kind: AutoChessAnswerKind,
        catalog: GameCatalog,
        now: Date = Date()
    ) -> [AutoChessPrepEvent] {
        guard let heroIdx = state.heroes.firstIndex(where: { $0.id == studentID }) else { return [] }
        var hero = state.heroes[heroIdx]
        let ratio = teamCompensationRatio(for: hero.teamIndex)
        var events: [AutoChessPrepEvent] = []

        // 1. Personal score (always exact raw value for fair MVP) & team score (compensated by ratio).
        let rawScore = kind.scoreValue
        hero.personalScore += rawScore
        hero.answerCount += 1
        state.totalAnswersRecorded += 1
        if state.config.mode.isTeamMode {
            state.teamScoreFractions[hero.teamIndex, default: 0] += Double(rawScore) * ratio
        }

        // 2. Battery charge (cap 3).
        if kind.batteryGain > 0 {
            hero.batteries = min(3, hero.batteries + kind.batteryGain)
        }

        // 3. XP growth & 1★–5★ evolution + 5★ resonance overflow.
        let xpGain = Double(kind.xpValue) * ratio
        let totalXP = hero.xpFraction + xpGain
        let wholeXP = Int(totalXP.rounded(.down))
        hero.xp += wholeXP
        hero.xpFraction = totalXP - Double(wholeXP)

        events.append(contentsOf: applyHeroProgression(&hero))

        // 4. Egg progress -> automatic minion drop via Smart Gravity.
        let blessings = state.teamBlessings[hero.teamIndex, default: []]
        let extraEgg = blessings.contains(.goldAnswerSlime) ? 0.5 : 0.0
        hero.eggProgress += (1.0 + extraEgg) * ratio
        let interval = Double(eggInterval)
        var eggsToHatch = 0
        while hero.eggProgress >= interval {
            hero.eggProgress -= interval
            eggsToHatch += 1
        }

        state.heroes[heroIdx] = hero
        for _ in 0..<eggsToHatch {
            let species = draftMinionSpecies(for: studentID)
            events.append(contentsOf: grantMinion(to: studentID, species: species, star: 1))
        }

        // 5. Check solo personal goal crown.
        events.append(contentsOf: checkPersonalGoal(studentID: studentID))

        // 6. Check synergy tier increase & credit team Action Points (+1 AP per 2 points earned, cap 6).
        let effectiveTeam = state.config.mode.isTeamMode ? hero.teamIndex : 0
        events.append(contentsOf: checkAndRecordSynergyUpgrades(teamIndex: effectiveTeam))
        creditTeamActionPointProgress(teamIndex: effectiveTeam, points: rawScore)
        state.updatedAt = now
        return events
    }

    /// Awards the extra score, battery charge, and XP bonus to the first individually correct student (首答),
    /// and logs their per-prompt first-answer count. Never invoked on bulk all-select/all-right rounds.
    @discardableResult
    public mutating func awardFirstCorrectBonus(
        studentID: String,
        prompt: String? = nil,
        scoreBonus: Int = AutoChessFirstCorrectBonus.score,
        batteryBonus: Int = AutoChessFirstCorrectBonus.battery,
        xpBonus: Int = AutoChessFirstCorrectBonus.xp,
        now: Date = Date()
    ) -> [AutoChessPrepEvent] {
        guard let heroIdx = state.heroes.firstIndex(where: { $0.id == studentID }) else { return [] }
        var hero = state.heroes[heroIdx]
        let ratio = teamCompensationRatio(for: hero.teamIndex)
        var events: [AutoChessPrepEvent] = []

        if scoreBonus > 0 {
            hero.personalScore += scoreBonus
            if state.config.mode.isTeamMode {
                state.teamScoreFractions[hero.teamIndex, default: 0] += Double(scoreBonus) * ratio
            }
        }
        if batteryBonus > 0 {
            hero.batteries = min(3, hero.batteries + batteryBonus)
        }
        if xpBonus > 0 {
            let totalXP = hero.xpFraction + Double(xpBonus) * ratio
            let wholeXP = Int(totalXP.rounded(.down))
            hero.xp += wholeXP
            hero.xpFraction = totalXP - Double(wholeXP)
            events.append(contentsOf: applyHeroProgression(&hero))
        }
        hero.firstCorrectCount = (hero.firstCorrectCount ?? 0) + 1
        if let clean = prompt?.trimmingCharacters(in: .whitespacesAndNewlines), !clean.isEmpty {
            var map = hero.firstCorrectPrompts ?? [:]
            map[clean, default: 0] += 1
            hero.firstCorrectPrompts = map
        }
        state.heroes[heroIdx] = hero
        events.append(contentsOf: checkPersonalGoal(studentID: studentID))
        if scoreBonus > 0 {
            let effectiveTeam = state.config.mode.isTeamMode ? hero.teamIndex : 0
            creditTeamActionPointProgress(teamIndex: effectiveTeam, points: scoreBonus)
        }
        state.updatedAt = now
        return events
    }

    @discardableResult
    public mutating func recordClassRead(catalog: GameCatalog, now: Date = Date()) -> [AutoChessPrepEvent] {
        var allEvents: [AutoChessPrepEvent] = []
        let ids = state.heroes.map(\.id)
        for id in ids {
            allEvents.append(contentsOf: recordAnswer(studentID: id, kind: .bookPraise, catalog: catalog, now: now))
        }
        for team in activeTeamIndices {
            state.teamSynergyCharges[team, default: 0] += 1
            allEvents.append(contentsOf: checkAndRecordSynergyUpgrades(teamIndex: team))
        }
        state.updatedAt = now
        return allEvents
    }

    @discardableResult
    public mutating func ingestMiniGameRewards(
        _ rewards: [AutoChessMiniGameReward],
        catalog: GameCatalog,
        now: Date = Date()
    ) throws -> [AutoChessPrepEvent] {
        var events: [AutoChessPrepEvent] = []
        for reward in rewards {
            switch reward {
            case .memoryPair(let studentID):
                events.append(contentsOf: recordAnswer(studentID: studentID, kind: .bookHighlight, catalog: catalog, now: now))
                let species = draftMinionSpecies(for: studentID)
                events.append(contentsOf: grantMinion(to: studentID, species: species, star: 1))

            case .raceStep(let studentID, let hitGift, let finished):
                events.append(contentsOf: recordAnswer(studentID: studentID, kind: .bookPraise, catalog: catalog, now: now))
                if hitGift {
                    let species = draftMinionSpecies(for: studentID)
                    events.append(contentsOf: grantMinion(to: studentID, species: species, star: 2))
                }
                if finished {
                    events.append(contentsOf: grantScore(to: studentID, amount: 3))
                    if let hero = state.heroes.first(where: { $0.id == studentID }) {
                        let team = state.config.mode.isTeamMode ? hero.teamIndex : 0
                        state.teamSynergyCharges[team, default: 0] += 3
                        events.append(contentsOf: checkAndRecordSynergyUpgrades(teamIndex: team))
                    }
                }

            case .arenaWin(let studentID, let streak):
                events.append(contentsOf: recordAnswer(studentID: studentID, kind: .bookHighlight, catalog: catalog, now: now))
                if let idx = state.heroes.firstIndex(where: { $0.id == studentID }) {
                    state.heroes[idx].batteries = min(3, state.heroes[idx].batteries + 1)
                }
                if streak >= 3 && streak % 3 == 0 {
                    let species = draftMinionSpecies(for: studentID)
                    events.append(contentsOf: grantMinion(to: studentID, species: species, star: 2))
                }

            case .bossOrCampAnswer(let studentID, let stars):
                events.append(contentsOf: recordAnswer(studentID: studentID, kind: .quiz(stars: stars), catalog: catalog, now: now))

            case .bossOrCampClear(let studentIDs, let winnerIDs):
                let gearPool = ["greatSword", "runeArmor", "actionRing", "starlightBlade", "mithrilPlate", "rubyHeartPendant"]
                for id in studentIDs {
                    let picked = gearPool[nextInt(gearPool.count)]
                    events.append(contentsOf: try equipOrForge(studentID: id, itemID: picked, catalog: catalog))
                }
                for winner in winnerIDs {
                    events.append(contentsOf: grantScore(to: winner, amount: 3))
                }

            case .brawlPlacement(let ranking):
                for (place, id) in ranking.enumerated() {
                    let bonusScore = max(1, 5 - place)
                    events.append(contentsOf: grantScore(to: id, amount: bonusScore))
                    let itemID = place == 0 ? "starlightBlade" : (place == 1 ? "frostWand" : "oakSlingshot")
                    events.append(contentsOf: try equipOrForge(studentID: id, itemID: itemID, catalog: catalog))
                }
            }
        }
        state.updatedAt = now
        return events
    }

    /// Returns queued prep events sorted by waterfall phase (`drop -> evolve -> gearAndSynergy`) and clears the queue.
    public mutating func consumePrepQueue() -> [AutoChessPrepEvent] {
        let sorted = state.pendingPrepQueue.sorted { $0.phase < $1.phase }
        state.pendingPrepQueue.removeAll()
        return sorted
    }

    private mutating func applyHeroProgression(_ hero: inout AutoChessHero) -> [AutoChessPrepEvent] {
        var events: [AutoChessPrepEvent] = []
        let thresholds = starThresholds
        while hero.star < 5 && hero.xp >= thresholds[hero.star] {
            hero.star += 1
            let event = AutoChessPrepEvent(
                id: nextDeterministicUUID(),
                phase: .evolve,
                studentID: hero.id,
                teamIndex: hero.teamIndex,
                kind: .heroStarUp,
                summary: "\(hero.name) 升至 \(hero.star)★",
                star: hero.star
            )
            events.append(event)
            state.pendingPrepQueue.append(event)
        }

        if hero.star == 5 {
            let overflowXP = max(0, hero.xp - thresholds[4])
            let targetResonance = overflowXP / resonanceStep
            while hero.resonance < targetResonance {
                hero.resonance += 1
                hero.personalScore += 2
                if state.config.mode.isTeamMode {
                    let ratio = teamCompensationRatio(for: hero.teamIndex)
                    state.teamScoreFractions[hero.teamIndex, default: 0] += 2.0 * ratio
                }
                let event = AutoChessPrepEvent(
                    id: nextDeterministicUUID(),
                    phase: .evolve,
                    studentID: hero.id,
                    teamIndex: hero.teamIndex,
                    kind: .heroResonanceUp,
                    summary: "\(hero.name) 神化共鸣 +\(hero.resonance)（全属性+8% · 积分+2）"
                )
                events.append(event)
                state.pendingPrepQueue.append(event)
            }
        }
        return events
    }

    @discardableResult
    private mutating func grantScore(to studentID: String, amount: Int) -> [AutoChessPrepEvent] {
        guard amount > 0, let idx = state.heroes.firstIndex(where: { $0.id == studentID }) else { return [] }
        state.heroes[idx].personalScore += amount
        if state.config.mode.isTeamMode {
            let team = state.heroes[idx].teamIndex
            state.teamScoreFractions[team, default: 0] += Double(amount) * teamCompensationRatio(for: team)
        }
        return checkPersonalGoal(studentID: studentID)
    }

    @discardableResult
    private mutating func checkPersonalGoal(studentID: String) -> [AutoChessPrepEvent] {
        guard case .soloTarget(_, let perStudentGoal) = state.config.mode,
              let idx = state.heroes.firstIndex(where: { $0.id == studentID }) else {
            return []
        }
        if !state.heroes[idx].reachedPersonalGoal && state.heroes[idx].personalScore >= perStudentGoal {
            state.heroes[idx].reachedPersonalGoal = true
            let event = AutoChessPrepEvent(
                id: nextDeterministicUUID(),
                phase: .evolve,
                studentID: studentID,
                teamIndex: 0,
                kind: .personalGoalCrown,
                summary: "\(state.heroes[idx].name) 率先达标，戴上👑通关金冠！"
            )
            state.pendingPrepQueue.append(event)
            return [event]
        }
        return []
    }

    @discardableResult
    private mutating func checkAndRecordSynergyUpgrades(teamIndex: Int) -> [AutoChessPrepEvent] {
        let effectiveTeam = state.config.mode.isTeamMode ? teamIndex : 0
        var water = state.teamSynergyHighWater[effectiveTeam, default: [:]]
        var events: [AutoChessPrepEvent] = []
        for syn in activeSynergies(forTeam: effectiveTeam) {
            let prev = water[syn.faction, default: .none]
            if syn.tier > prev {
                water[syn.faction] = syn.tier
                let ownerID = state.heroes.first(where: { !state.config.mode.isTeamMode || $0.teamIndex == effectiveTeam })?.id ?? ""
                let event = AutoChessPrepEvent(
                    id: nextDeterministicUUID(),
                    phase: .gearAndSynergy,
                    studentID: ownerID,
                    teamIndex: effectiveTeam,
                    kind: .synergyUpgraded,
                    summary: "\(syn.faction.icon)\(syn.faction.title) 羁绊点亮 \(syn.tier.title)（\(syn.totalCount)）：\(syn.summary)"
                )
                events.append(event)
                state.pendingPrepQueue.append(event)
            }
        }
        state.teamSynergyHighWater[effectiveTeam] = water
        return events
    }

    // MARK: - Scores & Standings

    public var totalClassScore: Int {
        state.heroes.reduce(0) { $0 + $1.personalScore }
    }

    public func teamScore(for teamIndex: Int) -> Int {
        if !state.config.mode.isTeamMode { return totalClassScore }
        return Int(state.teamScoreFractions[teamIndex, default: 0].rounded())
            + state.teamBonusScores[teamIndex, default: 0]
    }

    public func teamRankings() -> [(teamIndex: Int, score: Int)] {
        activeTeamIndices
            .map { (teamIndex: $0, score: teamScore(for: $0)) }
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                return $0.teamIndex < $1.teamIndex
            }
    }

    public func mvpStudentID() -> String? {
        state.heroes.max {
            if $0.personalScore != $1.personalScore { return $0.personalScore < $1.personalScore }
            if $0.star != $1.star { return $0.star < $1.star }
            return $0.id > $1.id
        }?.id
    }

    // MARK: - Battle Simulation & Quiz Shield Lock

    @discardableResult
    public mutating func beginBattle(
        stage requestedStage: Int? = nil,
        kind requestedKind: AutoChessBattleKind? = nil,
        catalog: GameCatalog,
        now: Date = Date()
    ) -> AutoChessBattleState {
        let stage = min(state.config.totalStages, max(1, requestedStage ?? state.currentStage))
        state.currentStage = stage

        let resolvedKind: AutoChessBattleKind
        if let requestedKind {
            resolvedKind = requestedKind
        } else if stage >= state.config.totalStages {
            resolvedKind = .finalBoss
        } else if state.config.mode.isTeamMode && stage == max(2, state.config.totalStages / 2) {
            resolvedKind = .teamShowdown
        } else {
            resolvedKind = .standardWave
        }

        let bossList = catalog.monsters.filter(\.boss)
        let pickedBoss = bossList.isEmpty
            ? nil
            : bossList[(stage - 1) % bossList.count]
        let bossSpecies = pickedBoss?.id ?? "caveTroll"
        let bossName = pickedBoss?.name ?? "洞穴巨魔"

        let shieldThresholds: [Double]
        switch resolvedKind {
        case .standardWave:
            shieldThresholds = stage >= 4 ? [0.70, 0.35] : [0.70]
        case .teamShowdown:
            shieldThresholds = [0.65]
        case .finalBoss:
            shieldThresholds = [0.75, 0.50, 0.25]
        }

        let laneTeamsList: [[Int]]
        switch resolvedKind {
        case .standardWave:
            laneTeamsList = state.config.mode.isTeamMode
                ? activeTeamIndices.map { [$0] }
                : [[0]]
        case .teamShowdown, .finalBoss:
            laneTeamsList = [activeTeamIndices]
        }

        var lanes: [AutoChessLaneBattle] = []
        for (laneIdx, teamsInLane) in laneTeamsList.enumerated() {
            let laneHeroes = state.heroes.filter {
                !state.config.mode.isTeamMode || teamsInLane.contains($0.teamIndex)
            }
            var heroVitals: [String: AutoChessHeroBattleVital] = [:]
            var minionHP: [UUID: Int] = [:]
            var minionMaxHP: [UUID: Int] = [:]
            var unitPositions: [String: AutoChessUnitCombatState] = [:]
            let initialEnemyFrontX: Double = resolvedKind == .teamShowdown ? 0.84 : 0.90
            var totalPower = 0

            for team in teamsInLane {
                let syn = activeSynergies(forTeam: team)
                if (syn.first { $0.faction == .astral }?.tier ?? .none) >= .gold {
                    for h in laneHeroes where !state.config.mode.isTeamMode || h.teamIndex == team {
                        if let i = state.heroes.firstIndex(where: { $0.id == h.id }) {
                            state.heroes[i].batteries = min(3, state.heroes[i].batteries + 1)
                        }
                    }
                }
            }

            for hero in laneHeroes {
                let blessings = state.teamBlessings[hero.teamIndex, default: []]
                let awaken = blessings.contains(.prismaticAwakenNextBattle)
                let syn = activeSynergies(forTeam: hero.teamIndex)
                let stats = heroCombatStats(for: hero, synergies: syn, catalog: catalog, awakenAll: awaken)
                heroVitals[hero.id] = AutoChessHeroBattleVital(
                    hp: stats.maxHP,
                    maxHP: stats.maxHP,
                    shield: stats.startShield,
                    alive: true,
                    rageMark: hero.rageMark
                )
                let hDeploy = stats.row.deployDepth
                let hInRange = !stats.isMelee && (initialEnemyFrontX - hDeploy) <= stats.attackRange
                unitPositions[hero.id] = AutoChessUnitCombatState(
                    unitID: hero.id,
                    ownerID: hero.id,
                    teamIndex: hero.teamIndex,
                    isHero: true,
                    row: stats.row,
                    isMelee: stats.isMelee,
                    depthX: hDeploy,
                    moveSpeed: stats.moveSpeed,
                    attackRange: stats.attackRange,
                    engaged: hInRange,
                    motion: hInRange ? .holding : .advancing
                )
                totalPower += stats.attack + stats.maxHP / 5
                for m in visibleMinions(for: hero) {
                    let mStats = minionCombatStats(for: m, catalog: catalog)
                    minionHP[m.id] = mStats.maxHP
                    minionMaxHP[m.id] = mStats.maxHP
                    let mDeploy = mStats.row.deployDepth
                    let mInRange = !mStats.isMelee && (initialEnemyFrontX - mDeploy) <= mStats.attackRange
                    unitPositions[m.id.uuidString] = AutoChessUnitCombatState(
                        unitID: m.id.uuidString,
                        ownerID: hero.id,
                        teamIndex: hero.teamIndex,
                        isHero: false,
                        row: mStats.row,
                        isMelee: mStats.isMelee,
                        depthX: mDeploy,
                        moveSpeed: mStats.moveSpeed,
                        attackRange: mStats.attackRange,
                        engaged: mInRange,
                        motion: mInRange ? .holding : .advancing
                    )
                    totalPower += mStats.attack + mStats.maxHP / 6
                }
            }

            let diffHPScale = Double(state.config.configDifficultyHealthPercent) / 100.0
            let totalWaves = resolvedKind == .teamShowdown ? 1 : (stage >= 5 ? 3 : 2)
            let mobMaxHP = max(95, Int((Double(max(50, totalPower)) * 1.85 * diffHPScale).rounded()))
            let stageScale = 1.0 + Double(stage - 1) * 0.16
            let bossMultiplier = resolvedKind == .finalBoss ? 5.0 : (resolvedKind == .teamShowdown ? 3.2 : 3.0)
            let bossMaxHP = max(210, Int((Double(max(90, totalPower)) * bossMultiplier * stageScale * diffHPScale).rounded()))

            lanes.append(AutoChessLaneBattle(
                laneIndex: laneIdx,
                teamIndices: teamsInLane,
                waveIndex: 1,
                totalWaves: totalWaves,
                mobHP: mobMaxHP,
                mobMaxHP: mobMaxHP,
                bossSpecies: bossSpecies,
                bossName: bossName,
                bossHP: bossMaxHP,
                bossMaxHP: bossMaxHP,
                shieldThresholds: shieldThresholds,
                heroVitals: heroVitals,
                minionHP: minionHP,
                enemyFrontX: initialEnemyFrontX,
                frontlineHolding: false,
                unitPositions: unitPositions,
                minionMaxHP: minionMaxHP
            ))
        }

        // Consume one-battle awakening blessings once battle begins.
        for team in activeTeamIndices {
            state.teamBlessings[team]?.removeAll { $0 == .prismaticAwakenNextBattle }
        }

        // Apply expedition map buffs & disruptions earned from dice skills, wonders, and Pioneer Camp arrival!
        var openingCrateDelay: Double = 3.5
        var openingHighlights: [String] = []
        if var board = state.mapBoard {
            for idx in lanes.indices {
                for team in lanes[idx].teamIndices {
                    guard var prog = board.teamProgress[team] else { continue }
                    let tName = state.config.mode.isTeamMode ? Self.teamLabel(team) : "全班"
                    if prog.pendingOpeningMorale {
                        lanes[idx].moraleBoostRemaining = max(lanes[idx].moraleBoostRemaining, 5.0)
                        prog.pendingOpeningMorale = false
                        openingHighlights.append("🚩 \(tName)触发开局狂暴 (+30% 输出 · 5秒)！")
                    }
                    if prog.pendingOpeningFreeze {
                        lanes[idx].chillRemaining = max(lanes[idx].chillRemaining, 5.5)
                        prog.pendingOpeningFreeze = false
                        openingHighlights.append("🧊 \(tName)受霜冻路障影响，开局减速 5.5 秒！")
                    }
                    if prog.pendingOpeningBonusMob && lanes[idx].mobHP > 0 {
                        let extra = max(10, (lanes[idx].mobMaxHP * 10) / 100)
                        lanes[idx].mobHP = min(lanes[idx].mobMaxHP + extra, lanes[idx].mobHP + extra)
                        lanes[idx].mobMaxHP = max(lanes[idx].mobMaxHP, lanes[idx].mobHP)
                        lanes[idx].incomingFlungCount += 1
                        prog.pendingOpeningBonusMob = false
                        openingHighlights.append("🌀 伏击怪群空降至\(tName)阵地！")
                    }
                    if prog.pendingFreeGadget {
                        openingCrateDelay = min(openingCrateDelay, 1.2)
                        prog.pendingFreeGadget = false
                    }
                    board.teamProgress[team] = prog
                }
            }
            board.pendingSkill = nil
            state.mapBoard = board
        }

        var initialHeroStats: [String: AutoChessHeroBattleStats] = [:]
        for hero in state.heroes {
            initialHeroStats[hero.id] = AutoChessHeroBattleStats(studentID: hero.id)
        }

        let timeLimit: Double = resolvedKind == .finalBoss ? 90 : (resolvedKind == .teamShowdown ? 75 : 60)
        let battle = AutoChessBattleState(
            stage: stage,
            kind: resolvedKind,
            lanes: lanes,
            timeLimit: timeLimit,
            timeRemaining: timeLimit,
            interTeamEvents: openingHighlights,
            nextBorderCrateAt: openingCrateDelay,
            heroStats: initialHeroStats
        )
        state.activeBattle = battle
        state.updatedAt = now
        return battle
    }

    @discardableResult
    public mutating func stepBattle(
        dt: Double,
        catalog: GameCatalog,
        now: Date = Date()
    ) -> AutoChessBattleStepResult {
        guard var battle = state.activeBattle, !battle.finished, dt > 0 else {
            return AutoChessBattleStepResult(battleFinished: state.activeBattle?.finished ?? false)
        }
        battle.elapsed += dt
        // Freeze the battle countdown while any lane is waiting for a shield-break quiz!
        let anyShieldWaiting = battle.lanes.contains { !$0.completed && !$0.failed && $0.shieldActive }
        if !anyShieldWaiting {
            battle.timeRemaining = max(0, battle.timeRemaining - dt)
        }

        var waitingSet = Set<Int>()
        var newlyCompleted: [Int] = []
        var interTeamBanner: String? = nil
        var interferenceFromLane: Int? = nil
        var interferenceToLane: Int? = nil
        var chargeEvents: [AutoChessChargeImpact] = []
        var defeatedMinionIDs: [UUID] = []
        var enemyAttackLaneSet = Set<Int>()
        var crossLaneEvents: [AutoChessCrossLaneEvent] = []
        var borderCrateSpawned = false
        var damageDealtByLaneThisTick: [Int: Int] = [:]
        var chargesByLaneThisTick: [Int: Int] = [:]

        // Spawn a shared mystery crate directly astride a team dividing pillar in 2/3-team standard waves.
        let isMultiLaneWave = battle.kind == .standardWave && battle.lanes.count >= 2
        let activeLaneCount = battle.lanes.filter { !$0.completed && !$0.failed }.count
        if isMultiLaneWave && activeLaneCount >= 2 && !anyShieldWaiting && battle.activeBorderCrate == nil && battle.elapsed >= battle.nextBorderCrateAt {
            if let crate = makeBorderCrate(for: &battle) {
                battle.activeBorderCrate = crate
                borderCrateSpawned = true
            }
        }

        // Sub-step in <= 0.20s slices so melee travel, charge arrival, and enemy advance remain consistent across dt values.
        let sliceCount = max(1, Int(ceil(dt / 0.20)))
        let subDt = dt / Double(sliceCount)

        for idx in battle.lanes.indices {
            var lane = battle.lanes[idx]
            if lane.completed || lane.failed { continue }
            ensureUnitPositions(in: &lane, catalog: catalog)

            for _ in 0..<sliceCount {
                if lane.completed || lane.failed { break }
                if lane.moraleBoostRemaining > 0 {
                    lane.moraleBoostRemaining = max(0, lane.moraleBoostRemaining - subDt)
                }
                if lane.chillRemaining > 0 {
                    lane.chillRemaining = max(0, lane.chillRemaining - subDt)
                }
                if lane.giantBoostRemaining > 0 {
                    lane.giantBoostRemaining = max(0, lane.giantBoostRemaining - subDt)
                }

                // 1. Advance enemy line when no alive melee blocker pins them in contact.
                advanceEnemyFrontline(in: &lane, battleKind: battle.kind, dt: subDt)

                // 2. Move units toward attack range; melee units deal 0 DPS in transit and unleash Charge Strikes on contact!
                let stepCombat = stepLaneUnitsAndDPS(lane: &lane, dt: subDt, catalog: catalog)
                let lanePowerByTeam = stepCombat.dpsByTeam
                let moraleMult = lane.moraleBoostRemaining > 0 ? 1.30 : 1.0
                let giantMult = lane.giantBoostRemaining > 0 ? 1.35 : 1.0
                let totalDPS = lanePowerByTeam.values.reduce(0, +) * moraleMult * giantMult
                let chargeTotal = stepCombat.chargeDamageByTeam.values.reduce(0, +)
                if !lane.shieldActive && !stepCombat.charges.isEmpty {
                    chargeEvents.append(contentsOf: stepCombat.charges)
                    chargesByLaneThisTick[lane.laneIndex, default: 0] += stepCombat.charges.count
                }

                if lane.mobHP > 0 {
                    lane.pendingLaneDamage += totalDPS * subDt
                    let continuousDmg = Int(lane.pendingLaneDamage.rounded(.down))
                    if continuousDmg > 0 { lane.pendingLaneDamage -= Double(continuousDmg) }
                    let combined = continuousDmg + chargeTotal
                    if combined > 0 {
                        let dealt = min(lane.mobHP, combined)
                        lane.mobHP -= dealt
                        damageDealtByLaneThisTick[lane.laneIndex, default: 0] += dealt
                        var weights = lanePowerByTeam
                        for (t, cDmg) in stepCombat.chargeDamageByTeam {
                            weights[t, default: 0] += Double(cDmg)
                        }
                        distributeDamage(dealt, by: weights, into: &lane.damageByTeam)
                        recordHeroDamageAttribution(dealt: dealt, output: stepCombat, into: &battle.heroStats)
                    }
                    if lane.mobHP <= 0 {
                        lane.pendingLaneDamage = 0
                        if lane.waveIndex < lane.totalWaves {
                            lane.waveIndex += 1
                            lane.mobHP = lane.mobMaxHP
                            resetMeleeForNewContact(in: &lane, newEnemyFrontX: 0.92, clampMeleeMaxX: 0.56)
                        } else {
                            lane.mobHP = 0
                            lane.clearedMobs = true
                            resetMeleeForNewContact(in: &lane, newEnemyFrontX: 0.86, clampMeleeMaxX: 0.44)
                            // First team to clear mobs in team mode triggers Morale Surge + Cross-Team Interference!
                            if battle.lanes.count >= 2 && battle.firstMobClearTeam == nil,
                               let leadTeam = lane.teamIndices.first {
                                battle.firstMobClearTeam = leadTeam
                                lane.moraleBoostRemaining = max(lane.moraleBoostRemaining, 10.0)
                                let tName = Self.teamLabel(leadTeam)
                                let msg = "⚡ \(tName)率先清场！全军狂暴 +30%，向对手 Boss 注入护盾干扰！"
                                battle.interTeamEvents.append(msg)
                                interTeamBanner = msg
                                interferenceFromLane = lane.laneIndex
                                for hero in state.heroes where hero.teamIndex == leadTeam {
                                    _ = grantScore(to: hero.id, amount: 1)
                                }
                                for rIdx in battle.lanes.indices where rIdx != idx && !battle.lanes[rIdx].completed {
                                    let bonusHP = max(12, (battle.lanes[rIdx].bossMaxHP * 8) / 100)
                                    battle.lanes[rIdx].bossHP = min(battle.lanes[rIdx].bossMaxHP, battle.lanes[rIdx].bossHP + bonusHP)
                                    if interferenceToLane == nil { interferenceToLane = battle.lanes[rIdx].laneIndex }
                                }
                            }
                        }
                    } else {
                        let hit = applyEnemyRetaliationAndRegen(in: &lane, dt: subDt, isBoss: false, catalog: catalog, heroStats: &battle.heroStats)
                        if hit.didDamage { enemyAttackLaneSet.insert(lane.laneIndex) }
                        defeatedMinionIDs.append(contentsOf: hit.defeatedMinions)
                    }
                } else if lane.shieldActive {
                    // Shield lock: engaged auto-attacks only scratch the outer shield down to 25% floor, NEVER bypass the quiz.
                    if totalDPS > 0 {
                        let scratch = max(0, Int((totalDPS * 0.10 * subDt).rounded()))
                        let floorHP = max(1, lane.shieldMaxHP / 4)
                        lane.shieldHP = max(floorHP, lane.shieldHP - scratch)
                    }
                    waitingSet.insert(lane.laneIndex)
                } else {
                    lane.pendingLaneDamage += totalDPS * subDt
                    let continuousDmg = Int(lane.pendingLaneDamage.rounded(.down))
                    if continuousDmg > 0 { lane.pendingLaneDamage -= Double(continuousDmg) }
                    let rawDamage = continuousDmg + chargeTotal
                    if rawDamage > 0 {
                        var weights = lanePowerByTeam
                        for (t, cDmg) in stepCombat.chargeDamageByTeam {
                            weights[t, default: 0] += Double(cDmg)
                        }
                        if lane.triggeredShields < lane.shieldThresholds.count {
                            let threshold = lane.shieldThresholds[lane.triggeredShields]
                            let lockHP = max(1, Int((Double(lane.bossMaxHP) * threshold).rounded()))
                            if lane.bossHP - rawDamage <= lockHP {
                                let actual = max(0, lane.bossHP - lockHP)
                                lane.bossHP = lockHP
                                damageDealtByLaneThisTick[lane.laneIndex, default: 0] += actual
                                distributeDamage(actual, by: weights, into: &lane.damageByTeam)
                                recordHeroDamageAttribution(dealt: actual, output: stepCombat, into: &battle.heroStats)
                                lane.triggeredShields += 1
                                lane.shieldActive = true
                                lane.shieldMaxHP = max(30, lane.bossMaxHP / 4)
                                lane.shieldHP = lane.shieldMaxHP
                                lane.shieldQuizScore = 0
                                lane.shieldQuizTarget = state.config.resolvedShieldQuizTargetScore
                                lane.pendingLaneDamage = 0
                                waitingSet.insert(lane.laneIndex)
                            } else {
                                lane.bossHP -= rawDamage
                                damageDealtByLaneThisTick[lane.laneIndex, default: 0] += rawDamage
                                distributeDamage(rawDamage, by: weights, into: &lane.damageByTeam)
                                recordHeroDamageAttribution(dealt: rawDamage, output: stepCombat, into: &battle.heroStats)
                            }
                        } else {
                            let actual = min(lane.bossHP, rawDamage)
                            lane.bossHP -= actual
                            damageDealtByLaneThisTick[lane.laneIndex, default: 0] += actual
                            distributeDamage(actual, by: weights, into: &lane.damageByTeam)
                            recordHeroDamageAttribution(dealt: actual, output: stepCombat, into: &battle.heroStats)
                            if lane.bossHP <= 0 {
                                lane.bossHP = 0
                                lane.completed = true
                                newlyCompleted.append(lane.laneIndex)
                                if battle.firstFinishTeam == nil, let winTeam = lane.teamIndices.first {
                                    battle.firstFinishTeam = winTeam
                                }
                                markLaneCleared(&lane, battleKind: battle.kind)
                            }
                        }
                    }
                    if !lane.completed && !lane.shieldActive {
                        let hit = applyEnemyRetaliationAndRegen(in: &lane, dt: subDt, isBoss: true, catalog: catalog, heroStats: &battle.heroStats)
                        if hit.didDamage { enemyAttackLaneSet.insert(lane.laneIndex) }
                        defeatedMinionIDs.append(contentsOf: hit.defeatedMinions)
                    }
                }
            }

            battle.lanes[idx] = lane
        }

        // Resolve barrier-breaking monster knockovers and shared border mystery crate race AFTER writing back all lanes.
        if isMultiLaneWave && !anyShieldWaiting {
            // 1. Advance active border crate race across adjacent contending lanes.
            if var crate = battle.activeBorderCrate {
                var winnerLane: Int? = nil
                for laneID in crate.contenderLanes {
                    let gained = damageDealtByLaneThisTick[laneID, default: 0]
                    guard gained > 0 else { continue }
                    let updated = crate.damageProgress[laneID, default: 0] + gained
                    crate.damageProgress[laneID] = updated
                    if updated >= crate.goalDamage {
                        if let existing = winnerLane {
                            if updated > crate.damageProgress[existing, default: 0] {
                                winnerLane = laneID
                            }
                        } else {
                            winnerLane = laneID
                        }
                    }
                }
                if let winLane = winnerLane {
                    let rival = crate.contenderLanes.first(where: { $0 != winLane })
                        ?? pickRivalLane(from: winLane, in: battle)
                    let gadgets = AutoChessGadgetKind.allCases
                    let rolled = gadgets[nextInt(gadgets.count)]
                    battle.activeBorderCrate = nil
                    battle.nextBorderCrateAt = battle.elapsed + 11.5
                    if let targetLane = rival {
                        let fired = applyCrossLaneEvent(
                            kind: .gadget(rolled),
                            fromLane: winLane,
                            toLane: targetLane,
                            explicitDivider: crate.dividerIndex,
                            fromCrate: true,
                            in: &battle
                        )
                        crossLaneEvents.append(contentsOf: fired)
                    }
                } else {
                    // Drop the crate cleanly if fewer than 2 contenders remain active.
                    let liveContenders = crate.contenderLanes.filter { lid in
                        battle.lanes.first(where: { $0.laneIndex == lid }).map { !$0.completed && !$0.failed } ?? false
                    }
                    if liveContenders.count >= 2 {
                        battle.activeBorderCrate = crate
                    } else {
                        battle.activeBorderCrate = nil
                        battle.nextBorderCrateAt = battle.elapsed + 10.0
                    }
                }
            }

            // 2. Heavy wave damage & melee Charge Strikes launch a tumbling monster straight over the team divider!
            for idx in battle.lanes.indices {
                let laneID = battle.lanes[idx].laneIndex
                guard !battle.lanes[idx].completed && !battle.lanes[idx].failed else { continue }
                let dealt = damageDealtByLaneThisTick[laneID, default: 0]
                let charges = chargesByLaneThisTick[laneID, default: 0]
                guard dealt > 0 || charges > 0 else { continue }
                let baseDenom = Double(max(45, battle.lanes[idx].mobMaxHP))
                let gain = (Double(dealt) / baseDenom) * 1.40 + Double(charges) * 0.42
                battle.lanes[idx].knockoutMeter += gain
                if battle.lanes[idx].knockoutMeter >= 1.0 {
                    battle.lanes[idx].knockoutMeter -= 1.0
                    if let targetLane = pickRivalLane(from: laneID, in: battle),
                       let tIdx = battle.lanes.firstIndex(where: { $0.laneIndex == targetLane }),
                       battle.lanes[tIdx].incomingFlungCount < 4 {
                        let species = pickFlingableMobSpecies()
                        let bonusHP = battle.lanes[tIdx].mobHP > 0
                            ? max(10, (battle.lanes[tIdx].mobMaxHP * 10) / 100)
                            : max(12, (battle.lanes[tIdx].bossMaxHP * 5) / 100)
                        let fired = applyCrossLaneEvent(
                            kind: .flungMob(species: species, bonusHP: bonusHP),
                            fromLane: laneID,
                            toLane: targetLane,
                            fromCrate: false,
                            in: &battle
                        )
                        crossLaneEvents.append(contentsOf: fired)
                    }
                }
            }
        }

        let waiting = waitingSet.sorted()
        let enemyAttackLanes = enemyAttackLaneSet.sorted()

        if battle.lanes.allSatisfy({ $0.completed || $0.failed }) {
            battle.activeBorderCrate = nil
            finalizeBattle(&battle, timedOut: false)
        } else if !anyShieldWaiting && battle.timeRemaining <= 0 {
            battle.activeBorderCrate = nil
            finalizeBattle(&battle, timedOut: true)
        }

        state.activeBattle = battle
        state.updatedAt = now
        return AutoChessBattleStepResult(
            waitingForQuizLanes: waiting,
            newlyCompletedLanes: newlyCompleted,
            battleFinished: battle.finished,
            interTeamBanner: interTeamBanner,
            interferenceFromLane: interferenceFromLane,
            interferenceToLane: interferenceToLane,
            chargeEvents: chargeEvents,
            defeatedMinionIDs: defeatedMinionIDs,
            enemyAttackLanes: enemyAttackLanes,
            crossLaneEvents: crossLaneEvents,
            borderCrateSpawned: borderCrateSpawned
        )
    }

    // MARK: - Barrier-Breaking Cross-Lane Interactions & Border Crates

    private static let flingableMobPool = ["slime", "hopShroom", "acornBandit", "wolf", "goblinArcher", "bubbleCrab"]

    private mutating func pickFlingableMobSpecies() -> String {
        Self.flingableMobPool[nextInt(Self.flingableMobPool.count)]
    }

    private func dividerIndex(between laneA: Int, and laneB: Int, laneCount: Int) -> Int {
        if laneCount <= 2 { return 0 }
        let lo = min(laneA, laneB)
        return min(laneCount - 2, max(0, lo))
    }

    private func pickRivalLane(from sourceLane: Int, in battle: AutoChessBattleState) -> Int? {
        // Favor the currently leading active rival lane to keep multi-team races exciting.
        let candidates = battle.lanes.filter { $0.laneIndex != sourceLane && !$0.completed && !$0.failed }
        return candidates.max { lhs, rhs in
            if abs(lhs.progressFraction - rhs.progressFraction) > 0.01 {
                return lhs.progressFraction < rhs.progressFraction
            }
            return lhs.laneIndex > rhs.laneIndex
        }?.laneIndex
    }

    private mutating func makeBorderCrate(for battle: inout AutoChessBattleState) -> AutoChessBorderCrate? {
        let count = battle.lanes.count
        guard battle.kind == .standardWave, count >= 2 else { return nil }
        let dividerCount = count - 1
        for offset in 0..<dividerCount {
            let div = (battle.nextCrateDividerCursor + offset) % dividerCount
            let left = battle.lanes[div]
            let right = battle.lanes[div + 1]
            if !left.completed && !left.failed && !right.completed && !right.failed {
                battle.nextCrateDividerCursor = (div + 1) % dividerCount
                let avgMob = (left.mobMaxHP + right.mobMaxHP) / 2
                let goal = max(18, Int((Double(avgMob) * 0.34).rounded()))
                return AutoChessBorderCrate(
                    id: nextDeterministicUUID(),
                    dividerIndex: div,
                    contenderLanes: [left.laneIndex, right.laneIndex],
                    damageProgress: [left.laneIndex: 0, right.laneIndex: 0],
                    goalDamage: goal,
                    spawnedAtElapsed: battle.elapsed
                )
            }
        }
        return nil
    }

    /// Manually drops a shared mystery crate onto a dividing barrier (used by the teacher hype toolbar).
    @discardableResult
    public mutating func spawnBorderCrateNow(now: Date = Date()) -> AutoChessBorderCrate? {
        guard var battle = state.activeBattle, !battle.finished else { return nil }
        guard let crate = makeBorderCrate(for: &battle) else { return nil }
        battle.activeBorderCrate = crate
        state.activeBattle = battle
        state.updatedAt = now
        return crate
    }

    /// Manually fires a whimsical cross-lane event (e.g. knocking a monster across the border or firing a gadget).
    @discardableResult
    public mutating func triggerCrossLaneEvent(
        kind: AutoChessCrossLaneEventKind,
        fromLane requestedFrom: Int? = nil,
        toLane requestedTo: Int? = nil,
        now: Date = Date()
    ) -> [AutoChessCrossLaneEvent] {
        guard var battle = state.activeBattle, !battle.finished, battle.lanes.count >= 2 else { return [] }
        let activeLanes = battle.lanes.filter { !$0.completed && !$0.failed }
        guard activeLanes.count >= 2 else { return [] }
        let fromLane: Int
        if let requestedFrom, activeLanes.contains(where: { $0.laneIndex == requestedFrom }) {
            fromLane = requestedFrom
        } else {
            fromLane = activeLanes[nextInt(activeLanes.count)].laneIndex
        }
        let toLane: Int
        if let requestedTo, requestedTo != fromLane, activeLanes.contains(where: { $0.laneIndex == requestedTo }) {
            toLane = requestedTo
        } else if let picked = pickRivalLane(from: fromLane, in: battle) {
            toLane = picked
        } else {
            return []
        }
        let fired = applyCrossLaneEvent(kind: kind, fromLane: fromLane, toLane: toLane, fromCrate: false, in: &battle)
        state.activeBattle = battle
        state.updatedAt = now
        return fired
    }

    private mutating func recordBattleHighlight(_ message: String, into battle: inout AutoChessBattleState) {
        battle.interTeamEvents.append(message)
        if battle.interTeamEvents.count > 8 {
            battle.interTeamEvents.removeFirst(battle.interTeamEvents.count - 8)
        }
    }

    private mutating func applyCrossLaneEvent(
        kind: AutoChessCrossLaneEventKind,
        fromLane: Int,
        toLane: Int,
        explicitDivider: Int? = nil,
        fromCrate: Bool,
        in battle: inout AutoChessBattleState
    ) -> [AutoChessCrossLaneEvent] {
        guard let srcIdx = battle.lanes.firstIndex(where: { $0.laneIndex == fromLane }),
              let dstIdx = battle.lanes.firstIndex(where: { $0.laneIndex == toLane }) else {
            return []
        }
        let srcTeam = battle.lanes[srcIdx].teamIndices.first ?? fromLane
        let dstTeam = battle.lanes[dstIdx].teamIndices.first ?? toLane
        let srcName = Self.teamLabel(srcTeam)
        let dstName = Self.teamLabel(dstTeam)
        let div = explicitDivider ?? dividerIndex(between: fromLane, and: toLane, laneCount: battle.lanes.count)
        var emitted: [AutoChessCrossLaneEvent] = []

        switch kind {
        case .flungMob(let rawSpecies, let rawBonus):
            let species = rawSpecies.isEmpty ? pickFlingableMobSpecies() : rawSpecies
            let bonus: Int
            if battle.lanes[dstIdx].mobHP > 0 {
                bonus = rawBonus > 0 ? rawBonus : max(10, (battle.lanes[dstIdx].mobMaxHP * 10) / 100)
                battle.lanes[dstIdx].mobHP = min(battle.lanes[dstIdx].mobMaxHP, battle.lanes[dstIdx].mobHP + bonus)
                battle.lanes[dstIdx].enemyFrontX = max(0.24, battle.lanes[dstIdx].enemyFrontX - 0.04)
            } else if !battle.lanes[dstIdx].shieldActive && !battle.lanes[dstIdx].completed {
                bonus = rawBonus > 0 ? rawBonus : max(12, (battle.lanes[dstIdx].bossMaxHP * 5) / 100)
                battle.lanes[dstIdx].bossHP = min(battle.lanes[dstIdx].bossMaxHP, battle.lanes[dstIdx].bossHP + bonus)
            } else {
                bonus = 0
            }
            battle.lanes[dstIdx].incomingFlungCount += 1
            let msg = "💥 全垒打！\(srcName)把小怪拍飞砸进了\(dstName)阵地！"
            recordBattleHighlight(msg, into: &battle)
            emitted.append(AutoChessCrossLaneEvent(
                id: nextDeterministicUUID(),
                kind: .flungMob(species: species, bonusHP: bonus),
                fromLane: fromLane,
                toLane: toLane,
                dividerIndex: div,
                banner: msg,
                fromCrate: fromCrate
            ))

        case .gadget(let gadget):
            switch gadget {
            case .prankBomb:
                if !battle.lanes[dstIdx].completed && !battle.lanes[dstIdx].shieldActive {
                    resetMeleeForNewContact(
                        in: &battle.lanes[dstIdx],
                        newEnemyFrontX: battle.lanes[dstIdx].enemyFrontX,
                        clampMeleeMaxX: 0.42
                    )
                }
                let msg = "🧨 \(srcName)丢出弹跳炸弹！把\(dstName)前排炸回重新冲锋！"
                recordBattleHighlight(msg, into: &battle)
                emitted.append(AutoChessCrossLaneEvent(
                    id: nextDeterministicUUID(),
                    kind: .gadget(.prankBomb),
                    fromLane: fromLane,
                    toLane: toLane,
                    dividerIndex: div,
                    banner: msg,
                    fromCrate: fromCrate
                ))

            case .frostFreeze:
                battle.lanes[dstIdx].chillRemaining = max(battle.lanes[dstIdx].chillRemaining, 5.5)
                let msg = "🧊 \(srcName)投出寒冰冻冻弹！\(dstName)全军减速 5.5 秒！"
                recordBattleHighlight(msg, into: &battle)
                emitted.append(AutoChessCrossLaneEvent(
                    id: nextDeterministicUUID(),
                    kind: .gadget(.frostFreeze),
                    fromLane: fromLane,
                    toLane: toLane,
                    dividerIndex: div,
                    banner: msg,
                    fromCrate: fromCrate
                ))

            case .giantPotion:
                battle.lanes[srcIdx].giantBoostRemaining = max(battle.lanes[srcIdx].giantBoostRemaining, 6.5)
                let msg = "🍄 \(srcName)喝下超级巨化糖！前排变巨 (+35% 输出) 并拍飞小怪！"
                recordBattleHighlight(msg, into: &battle)
                emitted.append(AutoChessCrossLaneEvent(
                    id: nextDeterministicUUID(),
                    kind: .gadget(.giantPotion),
                    fromLane: fromLane,
                    toLane: fromLane,
                    dividerIndex: div,
                    banner: msg,
                    fromCrate: fromCrate
                ))
                // Dramatic combo: drinking Giant Potion immediately bats a flying monster across the wall!
                if battle.lanes[dstIdx].incomingFlungCount < 5 {
                    let bonusSpecies = pickFlingableMobSpecies()
                    let bonusHP = battle.lanes[dstIdx].mobHP > 0
                        ? max(10, (battle.lanes[dstIdx].mobMaxHP * 8) / 100)
                        : max(10, (battle.lanes[dstIdx].bossMaxHP * 4) / 100)
                    if battle.lanes[dstIdx].mobHP > 0 {
                        battle.lanes[dstIdx].mobHP = min(battle.lanes[dstIdx].mobMaxHP, battle.lanes[dstIdx].mobHP + bonusHP)
                    } else if !battle.lanes[dstIdx].shieldActive && !battle.lanes[dstIdx].completed {
                        battle.lanes[dstIdx].bossHP = min(battle.lanes[dstIdx].bossMaxHP, battle.lanes[dstIdx].bossHP + bonusHP)
                    }
                    battle.lanes[dstIdx].incomingFlungCount += 1
                    emitted.append(AutoChessCrossLaneEvent(
                        id: nextDeterministicUUID(),
                        kind: .flungMob(species: bonusSpecies, bonusHP: bonusHP),
                        fromLane: fromLane,
                        toLane: toLane,
                        dividerIndex: div,
                        banner: msg,
                        fromCrate: false
                    ))
                }

            case .tailwindDrum:
                battle.lanes[srcIdx].moraleBoostRemaining = max(battle.lanes[srcIdx].moraleBoostRemaining, 6.5)
                if battle.lanes[srcIdx].mobHP > 0 {
                    battle.lanes[srcIdx].enemyFrontX = min(0.92, battle.lanes[srcIdx].enemyFrontX + 0.08)
                }
                state.teamBonusScores[srcTeam, default: 0] += 1
                let msg = "💨 \(srcName)敲响疾风顺风鼓！全军狂暴加速 · 团队 +1 分！"
                recordBattleHighlight(msg, into: &battle)
                emitted.append(AutoChessCrossLaneEvent(
                    id: nextDeterministicUUID(),
                    kind: .gadget(.tailwindDrum),
                    fromLane: fromLane,
                    toLane: fromLane,
                    dividerIndex: div,
                    banner: msg,
                    fromCrate: fromCrate
                ))

            case .candySwapHeal:
                for (hid, var vital) in battle.lanes[srcIdx].heroVitals where vital.alive {
                    let beforeHP = vital.hp
                    vital.hp = min(vital.maxHP, vital.hp + max(2, (vital.maxHP * 35) / 100))
                    let healed = max(0, vital.hp - beforeHP)
                    if healed > 0 {
                        var st = battle.heroStats[hid] ?? AutoChessHeroBattleStats(studentID: hid)
                        st.healingDone += healed
                        battle.heroStats[hid] = st
                    }
                    battle.lanes[srcIdx].heroVitals[hid] = vital
                }
                for (mid, curHP) in battle.lanes[srcIdx].minionHP {
                    let cap = max(8, battle.lanes[srcIdx].minionMaxHP[mid] ?? max(1, curHP))
                    if curHP <= 0 {
                        battle.lanes[srcIdx].minionHP[mid] = cap
                        if var pos = battle.lanes[srcIdx].unitPositions[mid.uuidString] {
                            pos.depthX = pos.row.deployDepth
                            pos.engaged = !pos.isMelee && (battle.lanes[srcIdx].enemyFrontX - pos.depthX) <= pos.attackRange
                            pos.traveledSinceContact = 0
                            pos.motion = pos.engaged ? .holding : .advancing
                            battle.lanes[srcIdx].unitPositions[mid.uuidString] = pos
                        }
                    } else {
                        battle.lanes[srcIdx].minionHP[mid] = min(cap, curHP + max(2, (cap * 35) / 100))
                    }
                }
                // Sporty twist: toss a small consolation candy heal (+10% HP) across the fence to the rival's lowest alive hero.
                if let lowestRival = battle.lanes[dstIdx].heroVitals
                    .filter({ $0.value.alive })
                    .min(by: { Double($0.value.hp) / Double($0.value.maxHP) < Double($1.value.hp) / Double($1.value.maxHP) })?.key,
                   var rVital = battle.lanes[dstIdx].heroVitals[lowestRival] {
                    rVital.hp = min(rVital.maxHP, rVital.hp + max(1, (rVital.maxHP * 10) / 100))
                    battle.lanes[dstIdx].heroVitals[lowestRival] = rVital
                }
                let msg = "🍯 \(srcName)砸开分享糖罐！全军回血重振，顺手甩给\(dstName)一颗安慰糖！"
                recordBattleHighlight(msg, into: &battle)
                emitted.append(AutoChessCrossLaneEvent(
                    id: nextDeterministicUUID(),
                    kind: .gadget(.candySwapHeal),
                    fromLane: fromLane,
                    toLane: toLane,
                    dividerIndex: div,
                    banner: msg,
                    fromCrate: fromCrate
                ))
            }
        }

        battle.totalCrossLaneEvents += emitted.count
        return emitted
    }

    @discardableResult
    public mutating func resolveShieldQuiz(
        laneIndex: Int,
        answers: [(studentID: String, correct: Bool)],
        stars: Int,
        catalog: GameCatalog,
        firstCorrectID: String? = nil,
        prompt: String? = nil,
        now: Date = Date()
    ) throws -> AutoChessQuizOutcome {
        guard var battle = state.activeBattle,
              let laneIdx = battle.lanes.firstIndex(where: { $0.laneIndex == laneIndex }) else {
            throw GameError("当前没有进行中的战斗跑道。")
        }
        var lane = battle.lanes[laneIdx]

        var scoreAwards: [String: Int] = [:]
        var revived: [String] = []
        var stunned: [String] = []
        var revengeMultiplier = 1.0

        for entry in answers {
            var hs = battle.heroStats[entry.studentID] ?? AutoChessHeroBattleStats(studentID: entry.studentID)
            hs.quizAnswered += 1
            if entry.correct { hs.quizCorrect += 1 }
            battle.heroStats[entry.studentID] = hs
            if entry.correct {
                let beforeScore = state.heroes.first(where: { $0.id == entry.studentID })?.personalScore ?? 0
                _ = recordAnswer(studentID: entry.studentID, kind: .quiz(stars: stars), catalog: catalog, now: now)
                let afterScore = state.heroes.first(where: { $0.id == entry.studentID })?.personalScore ?? 0
                scoreAwards[entry.studentID, default: 0] += max(0, afterScore - beforeScore)

                if var vital = lane.heroVitals[entry.studentID], vital.rageMark || !vital.alive {
                    vital.hp = vital.maxHP
                    vital.alive = true
                    vital.rageMark = false
                    lane.heroVitals[entry.studentID] = vital
                    if var pos = lane.unitPositions[entry.studentID] {
                        pos.depthX = pos.row.deployDepth
                        pos.engaged = !pos.isMelee && (lane.enemyFrontX - pos.depthX) <= pos.attackRange
                        pos.traveledSinceContact = 0
                        pos.motion = pos.engaged ? .holding : .advancing
                        lane.unitPositions[entry.studentID] = pos
                    }
                    if let hIdx = state.heroes.firstIndex(where: { $0.id == entry.studentID }) {
                        state.heroes[hIdx].rageMark = false
                    }
                    revived.append(entry.studentID)
                    revengeMultiplier = max(revengeMultiplier, 2.0)
                    _ = grantScore(to: entry.studentID, amount: 1)
                    scoreAwards[entry.studentID, default: 0] += 1
                }
            } else {
                if var vital = lane.heroVitals[entry.studentID] {
                    vital.rageMark = true
                    lane.heroVitals[entry.studentID] = vital
                }
                if let hIdx = state.heroes.firstIndex(where: { $0.id == entry.studentID }) {
                    state.heroes[hIdx].rageMark = true
                }
            }
        }

        let correctAnswers = answers.filter(\.correct)
        let passed = !correctAnswers.isEmpty && correctAnswers.count * 2 >= max(1, answers.count)
        let activeTarget = max(2, lane.shieldQuizTarget > 0 ? lane.shieldQuizTarget : state.config.resolvedShieldQuizTargetScore)
        lane.shieldQuizTarget = activeTarget

        if passed {
            let roundShieldPoints = max(
                AutoChessAnswerKind.quiz(stars: stars).scoreValue,
                scoreAwards.values.reduce(0, +)
            )
            lane.shieldQuizScore += roundShieldPoints

            // Only an explicitly ranked individual first-correct student receives the speed highlight bonus (bulk select gets none).
            let verifiedFirst = firstCorrectID.flatMap { id in
                correctAnswers.contains(where: { $0.studentID == id }) ? id : nil
            }
            if let verifiedFirst {
                let extraScore = lane.highlightScoreAwarded < 4 ? AutoChessFirstCorrectBonus.score : 0
                _ = awardFirstCorrectBonus(
                    studentID: verifiedFirst,
                    prompt: prompt,
                    scoreBonus: extraScore,
                    batteryBonus: AutoChessFirstCorrectBonus.battery,
                    xpBonus: AutoChessFirstCorrectBonus.xp,
                    now: now
                )
                if extraScore > 0 {
                    scoreAwards[verifiedFirst, default: 0] += extraScore
                    lane.highlightScoreAwarded += extraScore
                }
            }

            // If cumulative shield-quiz score has not reached the target threshold, crack the shield visibly and continue to next question!
            if lane.shieldQuizScore < lane.shieldQuizTarget {
                let remainFrac = max(0.12, 1.0 - Double(lane.shieldQuizScore) / Double(max(1, lane.shieldQuizTarget)))
                lane.shieldHP = max(1, Int((Double(lane.shieldMaxHP) * remainFrac).rounded()))
                battle.lanes[laneIdx] = lane
                state.activeBattle = battle
                state.updatedAt = now
                return AutoChessQuizOutcome(
                    shieldBroken: false,
                    rebound: false,
                    totalBurstDamage: 0,
                    batteriesConsumed: 0,
                    revivedStudentIDs: revived,
                    stunnedStudentIDs: [],
                    scoreAwards: scoreAwards,
                    firstCorrectStudentID: verifiedFirst,
                    questionPassed: true,
                    shieldQuizScore: lane.shieldQuizScore,
                    shieldQuizTarget: lane.shieldQuizTarget,
                    gainedShieldScore: roundShieldPoints
                )
            }

            var batteriesConsumed = 0
            var burstPower = 0.0
            var damageShareWeights: [Int: Double] = [:]
            var heroBurstWeights: [String: Double] = [:]

            for entry in correctAnswers {
                guard let hIdx = state.heroes.firstIndex(where: { $0.id == entry.studentID }) else { continue }
                let hero = state.heroes[hIdx]
                let syn = activeSynergies(forTeam: hero.teamIndex)
                let stats = heroCombatStats(for: hero, synergies: syn, catalog: catalog)
                let minionBurst = visibleMinions(for: hero).reduce(0) {
                    $0 + minionCombatStats(for: $1, catalog: catalog).shieldBreakPower
                }

                let spent = hero.batteries
                batteriesConsumed += spent
                state.heroes[hIdx].batteries = 0

                let astralTier = syn.first { $0.faction == .astral }?.tier ?? .none
                let flameTier = syn.first { $0.faction == .flame }?.tier ?? .none
                let astralMult = astralTier >= .prismatic ? 2.0 : (astralTier >= .silver ? 1.35 : (astralTier >= .bronze ? 1.2 : 1.0))
                let flameMult = flameTier == .prismatic ? 1.5 : 1.0
                let blessingMult = state.teamBlessings[hero.teamIndex, default: []].contains(.prismaticDoubleUlt) ? 1.8 : 1.0

                let unitBurst = Double(stats.shieldBreakPower + minionBurst)
                    * (1.0 + Double(spent) * 0.60)
                    * astralMult
                    * flameMult
                    * blessingMult
                burstPower += unitBurst
                damageShareWeights[hero.teamIndex, default: 0] += unitBurst
                heroBurstWeights[hero.id, default: 0] += unitBurst
            }

            let totalBurst = max(lane.shieldHP + 15, Int((burstPower * revengeMultiplier * 2.2).rounded()))
            lane.shieldActive = false
            lane.shieldHP = 0
            lane.shieldQuizScore = lane.shieldQuizTarget
            let bossDamage = min(lane.bossHP, totalBurst)
            lane.bossHP = max(0, lane.bossHP - bossDamage)
            distributeDamage(bossDamage, by: damageShareWeights, into: &lane.damageByTeam)
            if bossDamage > 0 {
                let sumW = heroBurstWeights.values.reduce(0, +)
                if sumW > 0 {
                    var rem = bossDamage
                    let keys = heroBurstWeights.keys.sorted()
                    for (i, sid) in keys.enumerated() {
                        let share = (i == keys.count - 1)
                            ? max(0, rem)
                            : min(rem, max(0, Int((Double(bossDamage) * ((heroBurstWeights[sid] ?? 0) / sumW)).rounded())))
                        rem -= share
                        var hs = battle.heroStats[sid] ?? AutoChessHeroBattleStats(studentID: sid)
                        hs.shieldBreakDamage += share
                        battle.heroStats[sid] = hs
                    }
                }
            }

            // Rally fallen frontline minions back at 60% HP on shield shatter so they charge back into the fray.
            for (minionID, currentHP) in lane.minionHP where currentHP <= 0 {
                let maxMHP = max(8, lane.minionMaxHP[minionID] ?? 12)
                lane.minionHP[minionID] = max(1, (maxMHP * 60) / 100)
                let key = minionID.uuidString
                if var pos = lane.unitPositions[key] {
                    pos.depthX = pos.row.deployDepth
                    pos.engaged = !pos.isMelee && (lane.enemyFrontX - pos.depthX) <= pos.attackRange
                    pos.traveledSinceContact = 0
                    pos.motion = pos.engaged ? .holding : .advancing
                    lane.unitPositions[key] = pos
                }
            }

            var interTeamBanner: String? = nil
            var interferenceToLane: Int? = nil

            // First team to break shield in team mode earns +2 First-Break Lead Bonus & Cross-Arena Surge!
            if battle.lanes.count >= 2 && battle.firstShieldBreakTeam == nil,
               let leadTeam = lane.teamIndices.first {
                battle.firstShieldBreakTeam = leadTeam
                lane.moraleBoostRemaining = max(lane.moraleBoostRemaining, 10.0)
                for hero in state.heroes where hero.teamIndex == leadTeam {
                    _ = grantScore(to: hero.id, amount: 2)
                    scoreAwards[hero.id, default: 0] += 2
                }
                let tName = Self.teamLabel(leadTeam)
                let msg = "🔥 \(tName)率先破盾！团队 +2 分并触发狂暴压制！"
                battle.interTeamEvents.append(msg)
                interTeamBanner = msg
                for rIdx in battle.lanes.indices where rIdx != laneIdx && !battle.lanes[rIdx].completed {
                    if interferenceToLane == nil { interferenceToLane = battle.lanes[rIdx].laneIndex }
                }
            }

            if lane.bossHP == 0 {
                lane.completed = true
                if battle.firstFinishTeam == nil, let winTeam = lane.teamIndices.first {
                    battle.firstFinishTeam = winTeam
                }
                markLaneCleared(&lane, battleKind: battle.kind)
            }

            battle.lanes[laneIdx] = lane
            if battle.lanes.allSatisfy({ $0.completed || $0.failed }) {
                finalizeBattle(&battle, timedOut: false)
            }
            state.activeBattle = battle
            state.updatedAt = now
            return AutoChessQuizOutcome(
                shieldBroken: true,
                rebound: false,
                totalBurstDamage: bossDamage,
                batteriesConsumed: batteriesConsumed,
                revivedStudentIDs: revived,
                stunnedStudentIDs: [],
                scoreAwards: scoreAwards,
                interTeamBanner: interTeamBanner,
                interferenceToLane: interferenceToLane,
                firstCorrectStudentID: verifiedFirst,
                questionPassed: true,
                shieldQuizScore: lane.shieldQuizScore,
                shieldQuizTarget: lane.shieldQuizTarget,
                gainedShieldScore: roundShieldPoints
            )
        } else {
            // Quiz failed -> Boss shield rebound knocks down an alive frontline hero (with rageMark) and heals 8%.
            let heal = max(10, (lane.bossMaxHP * 8) / 100)
            lane.bossHP = min(lane.bossMaxHP, lane.bossHP + heal)

            // Prioritize frontmost alive row (front -> mid -> back, then alphabetical ID) to absorb shield rebound!
            let rowLookup = Dictionary(uniqueKeysWithValues: state.heroes.map { ($0.id, Self.formationRow(forClass: $0.classID)) })
            let targetHero = lane.heroVitals.keys
                .filter { lane.heroVitals[$0]?.alive == true }
                .min { lhs, rhs in
                    let lr = (rowLookup[lhs] ?? .back).frontPriority
                    let rr = (rowLookup[rhs] ?? .back).frontPriority
                    if lr != rr { return lr < rr }
                    return lhs < rhs
                }
            if let targetHero {
                lane.heroVitals[targetHero]?.hp = 0
                lane.heroVitals[targetHero]?.alive = false
                lane.heroVitals[targetHero]?.rageMark = true
                if var pos = lane.unitPositions[targetHero] {
                    pos.engaged = false
                    pos.motion = .defeated
                    lane.unitPositions[targetHero] = pos
                }
                if let hIdx = state.heroes.firstIndex(where: { $0.id == targetHero }) {
                    state.heroes[hIdx].rageMark = true
                }
                stunned.append(targetHero)
            }
            // Shockwave knocks remaining engaged melee back slightly so they must surge in again after recovery.
            resetMeleeForNewContact(in: &lane, newEnemyFrontX: max(lane.enemyFrontX, 0.84), clampMeleeMaxX: 0.46)

            // Check squad-wipe defeat on this lane (accumulated shield progress is preserved for revival/retry).
            let laneFailed = !lane.heroVitals.isEmpty && lane.heroVitals.values.allSatisfy { !$0.alive }
            if laneFailed {
                lane.failed = true
                lane.shieldActive = false
            }

            battle.lanes[laneIdx] = lane
            if laneFailed && battle.lanes.allSatisfy({ $0.completed || $0.failed }) {
                finalizeBattle(&battle, timedOut: false)
            }
            state.activeBattle = battle
            state.updatedAt = now
            return AutoChessQuizOutcome(
                shieldBroken: false,
                rebound: true,
                totalBurstDamage: 0,
                batteriesConsumed: 0,
                revivedStudentIDs: [],
                stunnedStudentIDs: stunned,
                scoreAwards: scoreAwards,
                questionPassed: false,
                shieldQuizScore: lane.shieldQuizScore,
                shieldQuizTarget: lane.shieldQuizTarget,
                gainedShieldScore: 0,
                laneFailed: laneFailed
            )
        }
    }

    /// Returns 2-color or 3-color normalized damage share (summing to 1.0) for the final boss tug-of-war bar.
    public func damageShare(in laneIndex: Int = 0) -> [Int: Double] {
        guard let lane = state.activeBattle?.lanes.first(where: { $0.laneIndex == laneIndex }) else {
            return [:]
        }
        let total = lane.damageByTeam.values.reduce(0, +)
        guard total > 0 else {
            let teams = lane.teamIndices
            guard !teams.isEmpty else { return [:] }
            let even = 1.0 / Double(teams.count)
            return Dictionary(uniqueKeysWithValues: teams.map { ($0, even) })
        }
        return lane.damageByTeam.mapValues { Double($0) / Double(total) }
    }

    private struct LaneStepCombatOutput {
        var dpsByTeam: [Int: Double] = [:]
        var chargeDamageByTeam: [Int: Int] = [:]
        var charges: [AutoChessChargeImpact] = []
        var heroDPSByOwner: [String: Double] = [:]
        var minionDPSByOwner: [String: Double] = [:]
        var heroChargeByOwner: [String: Int] = [:]
        var minionChargeByOwner: [String: Int] = [:]
        var chargeHitsByOwner: [String: Int] = [:]
    }

    private func recordHeroDamageAttribution(
        dealt: Int,
        output: LaneStepCombatOutput,
        into heroStats: inout [String: AutoChessHeroBattleStats]
    ) {
        guard dealt > 0 else { return }
        for (sid, hits) in output.chargeHitsByOwner where hits > 0 {
            var hs = heroStats[sid] ?? AutoChessHeroBattleStats(studentID: sid)
            hs.chargeHits += hits
            heroStats[sid] = hs
        }
        var weights: [(sid: String, isHero: Bool, w: Double)] = []
        for (sid, v) in output.heroDPSByOwner where v > 0 { weights.append((sid, true, v)) }
        for (sid, v) in output.minionDPSByOwner where v > 0 { weights.append((sid, false, v)) }
        for (sid, v) in output.heroChargeByOwner where v > 0 { weights.append((sid, true, Double(v) * 4.0)) }
        for (sid, v) in output.minionChargeByOwner where v > 0 { weights.append((sid, false, Double(v) * 4.0)) }
        let sum = weights.reduce(0.0) { $0 + $1.w }
        guard sum > 0 else { return }
        var rem = dealt
        for (i, entry) in weights.enumerated() {
            let share = (i == weights.count - 1)
                ? max(0, rem)
                : min(rem, max(0, Int((Double(dealt) * (entry.w / sum)).rounded())))
            rem -= share
            var hs = heroStats[entry.sid] ?? AutoChessHeroBattleStats(studentID: entry.sid)
            if entry.isHero { hs.heroDamage += share } else { hs.minionDamage += share }
            heroStats[entry.sid] = hs
        }
    }

    private func ensureUnitPositions(in lane: inout AutoChessLaneBattle, catalog: GameCatalog) {
        for hero in state.heroes where lane.heroVitals[hero.id] != nil {
            let alive = lane.heroVitals[hero.id]?.alive ?? false
            if lane.unitPositions[hero.id] == nil {
                let stats = heroCombatStats(for: hero, catalog: catalog)
                let deploy = stats.row.deployDepth
                let inRange = alive && !stats.isMelee && (lane.enemyFrontX - deploy) <= stats.attackRange
                lane.unitPositions[hero.id] = AutoChessUnitCombatState(
                    unitID: hero.id,
                    ownerID: hero.id,
                    teamIndex: hero.teamIndex,
                    isHero: true,
                    row: stats.row,
                    isMelee: stats.isMelee,
                    depthX: deploy,
                    moveSpeed: stats.moveSpeed,
                    attackRange: stats.attackRange,
                    engaged: inRange,
                    motion: !alive ? .defeated : (inRange ? .holding : .advancing)
                )
            }
            for minion in visibleMinions(for: hero) where lane.minionHP[minion.id] != nil {
                let key = minion.id.uuidString
                let mStats = minionCombatStats(for: minion, catalog: catalog)
                if lane.minionMaxHP[minion.id] == nil {
                    lane.minionMaxHP[minion.id] = max(lane.minionHP[minion.id] ?? mStats.maxHP, mStats.maxHP)
                }
                if lane.unitPositions[key] == nil {
                    let mAlive = alive && (lane.minionHP[minion.id] ?? 0) > 0
                    let deploy = mStats.row.deployDepth
                    let inRange = mAlive && !mStats.isMelee && (lane.enemyFrontX - deploy) <= mStats.attackRange
                    lane.unitPositions[key] = AutoChessUnitCombatState(
                        unitID: key,
                        ownerID: hero.id,
                        teamIndex: hero.teamIndex,
                        isHero: false,
                        row: mStats.row,
                        isMelee: mStats.isMelee,
                        depthX: deploy,
                        moveSpeed: mStats.moveSpeed,
                        attackRange: mStats.attackRange,
                        engaged: inRange,
                        motion: !mAlive ? .defeated : (inRange ? .holding : .advancing)
                    )
                }
            }
        }
    }

    private func isUnitAlive(_ pos: AutoChessUnitCombatState, in lane: AutoChessLaneBattle) -> Bool {
        guard lane.heroVitals[pos.ownerID]?.alive == true else { return false }
        if pos.isHero { return true }
        guard let uuid = UUID(uuidString: pos.unitID) else { return false }
        return (lane.minionHP[uuid] ?? 0) > 0
    }

    private func advanceEnemyFrontline(in lane: inout AutoChessLaneBattle, battleKind: AutoChessBattleKind, dt: Double) {
        let alivePositions = lane.unitPositions.values.filter { isUnitAlive($0, in: lane) }
        guard !alivePositions.isEmpty else {
            lane.frontlineHolding = false
            return
        }
        let blockingMelees = alivePositions.filter {
            $0.isMelee && (lane.enemyFrontX - $0.depthX) <= ($0.attackRange + 0.015)
        }
        if let frontBlockerX = blockingMelees.map(\.depthX).max() {
            lane.frontlineHolding = true
            lane.enemyFrontX = max(frontBlockerX + 0.105, lane.enemyFrontX)
            return
        }
        lane.frontlineHolding = false
        guard !lane.shieldActive, battleKind != .teamShowdown else { return }

        let nearestFriendlyX = alivePositions.map(\.depthX).max() ?? 0.10
        let hasAnyAliveMelee = alivePositions.contains(where: \.isMelee)
        if lane.mobHP > 0 {
            let marchSpeed = hasAnyAliveMelee ? 0.13 : 0.19
            let stopX = max(0.16, nearestFriendlyX + 0.10)
            if lane.enemyFrontX > stopX {
                lane.enemyFrontX = max(stopX, lane.enemyFrontX - marchSpeed * dt)
            }
        } else {
            let bossSpeed = hasAnyAliveMelee ? 0.06 : 0.13
            let stopX = max(0.24, nearestFriendlyX + 0.12)
            if lane.enemyFrontX > stopX {
                lane.enemyFrontX = max(stopX, lane.enemyFrontX - bossSpeed * dt)
            }
        }
    }

    private func resetMeleeForNewContact(in lane: inout AutoChessLaneBattle, newEnemyFrontX: Double, clampMeleeMaxX: Double) {
        lane.enemyFrontX = min(0.95, max(0.24, newEnemyFrontX))
        lane.frontlineHolding = false
        for (key, var pos) in lane.unitPositions {
            guard isUnitAlive(pos, in: lane) else {
                pos.engaged = false
                pos.motion = .defeated
                lane.unitPositions[key] = pos
                continue
            }
            if pos.isMelee {
                pos.depthX = min(pos.depthX, max(pos.row.deployDepth, clampMeleeMaxX))
                pos.engaged = false
                pos.traveledSinceContact = 0
                pos.motion = .advancing
            } else {
                let inRange = (lane.enemyFrontX - pos.depthX) <= pos.attackRange
                pos.engaged = inRange
                pos.motion = inRange ? .holding : .advancing
            }
            lane.unitPositions[key] = pos
        }
    }

    private func stepLaneUnitsAndDPS(lane: inout AutoChessLaneBattle, dt: Double, catalog: GameCatalog) -> LaneStepCombatOutput {
        var out = LaneStepCombatOutput()
        let chargeMinRunUp = 0.14
        let exposedDangerGap = 0.30
        let protectedVolleyMult = 1.12
        let exposedPenaltyMult = 0.75
        let isBossTarget = lane.mobHP <= 0

        for hero in state.heroes {
            guard let vital = lane.heroVitals[hero.id] else { continue }
            if !vital.alive {
                if var pos = lane.unitPositions[hero.id] {
                    pos.engaged = false
                    pos.motion = .defeated
                    lane.unitPositions[hero.id] = pos
                }
                for minion in visibleMinions(for: hero) {
                    let key = minion.id.uuidString
                    if var mPos = lane.unitPositions[key] {
                        mPos.engaged = false
                        mPos.motion = .defeated
                        lane.unitPositions[key] = mPos
                    }
                }
                continue
            }

            let syn = activeSynergies(forTeam: hero.teamIndex)
            let stats = heroCombatStats(for: hero, synergies: syn, catalog: catalog)
            let beastTier = syn.first { $0.faction == .beast }?.tier ?? .none
            let flameTier = syn.first { $0.faction == .flame }?.tier ?? .none
            let blessings = state.teamBlessings[hero.teamIndex, default: []]

            var beastSpeed = 0.0
            switch beastTier {
            case .bronze: beastSpeed = 0.18
            case .silver: beastSpeed = 0.35
            case .gold: beastSpeed = 0.60
            case .prismatic: beastSpeed = 0.85
            case .none: break
            }
            var baseSpeedMult = 1.0 + beastSpeed
            if blessings.contains(.silverAttackSpeed) { baseSpeedMult += 0.15 }
            if hero.reachedPersonalGoal { baseSpeedMult += 0.15 }
            let chillFactor = lane.chillRemaining > 0 ? 0.72 : 1.0
            baseSpeedMult *= chillFactor

            let giantHaste = lane.giantBoostRemaining > 0 ? 0.20 : 0.0
            let moveHaste = max(0.55, (1.0 + beastSpeed * 0.50 + (lane.moraleBoostRemaining > 0 ? 0.25 : 0.0) + giantHaste) * chillFactor)
            let chargeMult = (beastTier >= .gold || lane.moraleBoostRemaining > 0 || lane.giantBoostRemaining > 0) ? 2.10 : 1.65

            var heroHitBonus = 1.0
            if flameTier >= .silver { heroHitBonus += 0.20 }
            if flameTier >= .gold { heroHitBonus += 0.25 }
            if blessings.contains(.goldLightningChain) { heroHitBonus += 0.20 }
            if blessings.contains(.goldCritSplash) { heroHitBonus += 0.20 }

            func advanceAndEvaluate(
                unitID: String,
                baseAttack: Double,
                engagedMult: Double,
                roleSpeedBonus: Double,
                hitBonus: Double
            ) {
                guard var pos = lane.unitPositions[unitID] else { return }
                let gap = max(0, lane.enemyFrontX - pos.depthX)
                if gap > pos.attackRange {
                    let desiredStop = max(pos.depthX, lane.enemyFrontX - pos.attackRange * 0.90)
                    let maxStep = pos.moveSpeed * moveHaste * dt
                    let step = min(max(0, desiredStop - pos.depthX), maxStep)
                    pos.depthX = min(0.95, pos.depthX + step)
                    pos.traveledSinceContact += step
                    let remainingGap = max(0, lane.enemyFrontX - pos.depthX)
                    if remainingGap > pos.attackRange + 0.002 {
                        // Still running into position: strictly 0 attack DPS while out of reach!
                        pos.engaged = false
                        pos.motion = .advancing
                        lane.unitPositions[unitID] = pos
                        return
                    }
                }

                let effSpeed = baseSpeedMult + roleSpeedBonus
                if pos.isMelee {
                    let wasEngaged = pos.engaged
                    if !wasEngaged && pos.traveledSinceContact >= chargeMinRunUp {
                        let burst = max(4, Int((baseAttack * chargeMult * hitBonus).rounded()))
                        out.chargeDamageByTeam[hero.teamIndex, default: 0] += burst
                        if pos.isHero { out.heroChargeByOwner[hero.id, default: 0] += burst }
                        else { out.minionChargeByOwner[hero.id, default: 0] += burst }
                        out.chargeHitsByOwner[hero.id, default: 0] += 1
                        out.charges.append(AutoChessChargeImpact(
                            laneIndex: lane.laneIndex,
                            unitID: unitID,
                            ownerID: hero.id,
                            damage: burst,
                            isBoss: isBossTarget
                        ))
                        pos.chargeHitsLanded += 1
                        if !isBossTarget && !lane.shieldActive {
                            lane.enemyFrontX = min(0.93, lane.enemyFrontX + 0.025)
                        }
                    }
                    // Hug enemy frontline cleanly when engaged.
                    let contactX = max(pos.row.deployDepth, lane.enemyFrontX - pos.attackRange * 0.90)
                    pos.depthX = min(0.92, max(pos.depthX, contactX))
                    pos.engaged = true
                    pos.traveledSinceContact = 0
                    pos.motion = .engaged
                    let dps = baseAttack * engagedMult * effSpeed * hitBonus
                    out.dpsByTeam[hero.teamIndex, default: 0] += dps
                    if pos.isHero { out.heroDPSByOwner[hero.id, default: 0] += dps }
                    else { out.minionDPSByOwner[hero.id, default: 0] += dps }
                } else {
                    let currentGap = max(0, lane.enemyFrontX - pos.depthX)
                    let exposed = !lane.frontlineHolding && currentGap <= exposedDangerGap
                    if exposed && pos.depthX > 0.06 {
                        pos.depthX = max(0.06, pos.depthX - pos.moveSpeed * 0.30 * dt)
                    }
                    pos.engaged = true
                    pos.traveledSinceContact = 0
                    pos.motion = exposed ? .exposed : .holding
                    let formationMult = exposed ? exposedPenaltyMult : (lane.frontlineHolding ? protectedVolleyMult : 1.0)
                    let dps = baseAttack * effSpeed * hitBonus * formationMult
                    out.dpsByTeam[hero.teamIndex, default: 0] += dps
                    if pos.isHero { out.heroDPSByOwner[hero.id, default: 0] += dps }
                    else { out.minionDPSByOwner[hero.id, default: 0] += dps }
                }
                lane.unitPositions[unitID] = pos
            }

            advanceAndEvaluate(
                unitID: hero.id,
                baseAttack: Double(stats.attack),
                engagedMult: stats.engagedAttackMultiplier,
                roleSpeedBonus: stats.roleSpeedBonus,
                hitBonus: heroHitBonus
            )

            for minion in visibleMinions(for: hero) {
                let key = minion.id.uuidString
                guard (lane.minionHP[minion.id] ?? 0) > 0 else {
                    if var mPos = lane.unitPositions[key] {
                        mPos.engaged = false
                        mPos.motion = .defeated
                        lane.unitPositions[key] = mPos
                    }
                    continue
                }
                let mStats = minionCombatStats(for: minion, catalog: catalog)
                advanceAndEvaluate(
                    unitID: key,
                    baseAttack: Double(mStats.attack),
                    engagedMult: mStats.engagedAttackMultiplier,
                    roleSpeedBonus: mStats.roleSpeedBonus,
                    hitBonus: 1.0
                )
            }
        }

        // Refresh frontlineHolding immediately once melee movement settles for this slice.
        lane.frontlineHolding = lane.unitPositions.values.contains {
            $0.isMelee && $0.engaged && isUnitAlive($0, in: lane)
        }
        return out
    }

    private func applyEnemyRetaliationAndRegen(
        in lane: inout AutoChessLaneBattle,
        dt: Double,
        isBoss: Bool,
        catalog: GameCatalog,
        heroStats: inout [String: AutoChessHeroBattleStats]
    ) -> (didDamage: Bool, defeatedMinions: [UUID]) {
        var didDamage = false
        var defeatedMinions: [UUID] = []

        // Periodic Forest synergy regeneration every 3.0s for alive heroes & minions.
        lane.forestRegenAccumulator += dt
        if lane.forestRegenAccumulator >= 3.0 {
            lane.forestRegenAccumulator -= 3.0
            for hero in state.heroes where lane.heroVitals[hero.id]?.alive == true {
                let syn = activeSynergies(forTeam: hero.teamIndex)
                let forestTier = syn.first { $0.faction == .forest }?.tier ?? .none
                let pct: Double
                switch forestTier {
                case .bronze: pct = 0.05
                case .silver: pct = 0.10
                case .gold: pct = 0.16
                case .prismatic: pct = 0.24
                case .none: pct = 0
                }
                guard pct > 0 else { continue }
                var healedTotal = 0
                if var vital = lane.heroVitals[hero.id] {
                    let before = vital.hp
                    vital.hp = min(vital.maxHP, vital.hp + max(1, Int((Double(vital.maxHP) * pct).rounded())))
                    healedTotal += max(0, vital.hp - before)
                    lane.heroVitals[hero.id] = vital
                }
                for m in visibleMinions(for: hero) where (lane.minionHP[m.id] ?? 0) > 0 {
                    let cap = lane.minionMaxHP[m.id] ?? (lane.minionHP[m.id] ?? 1)
                    let cur = lane.minionHP[m.id] ?? 0
                    let next = min(cap, cur + max(1, Int((Double(cap) * pct).rounded())))
                    healedTotal += max(0, next - cur)
                    lane.minionHP[m.id] = next
                }
                if healedTotal > 0 {
                    var hs = heroStats[hero.id] ?? AutoChessHeroBattleStats(studentID: hero.id)
                    hs.healingDone += healedTotal
                    heroStats[hero.id] = hs
                }
            }
        }

        let aliveUnits = lane.unitPositions.values.filter { isUnitAlive($0, in: lane) }
        guard !aliveUnits.isEmpty else { return (false, []) }
        let nearestGap = aliveUnits.map { max(0, lane.enemyFrontX - $0.depthX) }.min() ?? 1.0
        guard lane.frontlineHolding || nearestGap <= 0.30 else { return (false, []) }

        let threatBase = Double(isBoss ? lane.bossMaxHP : lane.mobMaxHP)
        let incomingDPS = max(1.6, threatBase * (isBoss ? 0.017 : 0.022))
        lane.pendingRetaliationDamage += incomingDPS * dt
        let rawHit = Int(lane.pendingRetaliationDamage.rounded(.down))
        guard rawHit > 0 else { return (false, []) }
        lane.pendingRetaliationDamage -= Double(rawHit)

        // Strict aggro order: front -> mid -> back; within same row, melee before ranged and minions soak before heroes.
        guard let target = aliveUnits.min(by: { lhs, rhs in
            if lhs.row.frontPriority != rhs.row.frontPriority {
                return lhs.row.frontPriority < rhs.row.frontPriority
            }
            if lhs.isMelee != rhs.isMelee {
                return lhs.isMelee && !rhs.isMelee
            }
            if lhs.isHero != rhs.isHero {
                return !lhs.isHero && rhs.isHero
            }
            if abs(lhs.depthX - rhs.depthX) > 0.01 {
                return lhs.depthX > rhs.depthX
            }
            return lhs.unitID < rhs.unitID
        }) else {
            return (false, [])
        }

        if target.isHero {
            guard var vital = lane.heroVitals[target.unitID],
                  let hero = state.heroes.first(where: { $0.id == target.unitID }) else {
                return (false, [])
            }
            let stats = heroCombatStats(for: hero, catalog: catalog)
            let mitigation = target.motion == .exposed ? 0.0 : stats.armorMitigation
            var remaining = max(1, Int((Double(rawHit) * (1.0 - mitigation)).rounded()))
            var absorbedByShield = 0
            var hpLost = 0
            if vital.shield > 0 {
                let absorbed = min(vital.shield, remaining)
                vital.shield -= absorbed
                remaining -= absorbed
                absorbedByShield = absorbed
                didDamage = true
            }
            if remaining > 0 {
                // Keep a 15% survival floor during passive auto-attacks so classroom squads always reach the Boss quiz.
                let floorHP = max(1, (vital.maxHP * 15) / 100)
                let nextHP = max(floorHP, vital.hp - remaining)
                hpLost = max(0, vital.hp - nextHP)
                if nextHP < vital.hp { didDamage = true }
                vital.hp = nextHP
            }
            let totalAbsorbed = absorbedByShield + max(hpLost, remaining)
            var hs = heroStats[target.ownerID] ?? AutoChessHeroBattleStats(studentID: target.ownerID)
            hs.damageTaken += totalAbsorbed
            hs.shieldAbsorbed += absorbedByShield
            heroStats[target.ownerID] = hs
            lane.heroVitals[target.unitID] = vital
        } else if let minionUUID = UUID(uuidString: target.unitID),
                  let owner = state.heroes.first(where: { $0.id == target.ownerID }),
                  let minion = owner.minions.first(where: { $0.id == minionUUID }) {
            let mStats = minionCombatStats(for: minion, catalog: catalog)
            let mitigation = target.motion == .exposed ? 0.0 : mStats.armorMitigation
            let dealt = max(1, Int((Double(rawHit) * (1.0 - mitigation)).rounded()))
            let current = lane.minionHP[minionUUID] ?? 0
            let next = max(0, current - dealt)
            let actualTaken = max(1, current - next)
            var hs = heroStats[target.ownerID] ?? AutoChessHeroBattleStats(studentID: target.ownerID)
            hs.damageTaken += actualTaken
            heroStats[target.ownerID] = hs
            lane.minionHP[minionUUID] = next
            didDamage = true
            if next == 0 {
                var pos = target
                pos.engaged = false
                pos.motion = .defeated
                lane.unitPositions[target.unitID] = pos
                defeatedMinions.append(minionUUID)
                lane.frontlineHolding = lane.unitPositions.values.contains {
                    $0.isMelee && $0.engaged && isUnitAlive($0, in: lane)
                }
            }
        }

        return (didDamage, defeatedMinions)
    }

    private func distributeDamage(_ total: Int, by weights: [Int: Double], into target: inout [Int: Int]) {
        guard total > 0 else { return }
        let sum = weights.values.reduce(0, +)
        guard sum > 0 else {
            if let first = weights.keys.sorted().first {
                target[first, default: 0] += total
            }
            return
        }
        var remaining = total
        let sortedKeys = weights.keys.sorted()
        for (i, key) in sortedKeys.enumerated() {
            if i == sortedKeys.count - 1 {
                target[key, default: 0] += max(0, remaining)
            } else {
                let slice = Int((Double(total) * (weights[key, default: 0] / sum)).rounded())
                let clamped = min(remaining, max(0, slice))
                target[key, default: 0] += clamped
                remaining -= clamped
            }
        }
    }

    private mutating func markLaneCleared(_ lane: inout AutoChessLaneBattle, battleKind: AutoChessBattleKind) {
        if state.config.mode.isTeamMode {
            let winnerTeam = lane.damageByTeam.max(by: { $0.value < $1.value })?.key ?? lane.teamIndices.first
            if let winnerTeam {
                state.teamBonusScores[winnerTeam, default: 0] += 10
            }
        } else if battleKind == .finalBoss {
            for hero in state.heroes where lane.heroVitals[hero.id] != nil {
                _ = grantScore(to: hero.id, amount: 5)
            }
        }
    }

    /// Preview speed clear grade (`S`/`A`/`B`/`C`) and time-bonus points for a given remaining ratio.
    public static func timeGradeAndBonus(remaining: Double, limit: Double, timedOut: Bool = false) -> (grade: String, bonus: Int) {
        if timedOut || remaining <= 0.01 { return ("C", 0) }
        let ratio = limit > 0 ? remaining / limit : 0
        if ratio >= 0.45 { return ("S", 5) }
        if ratio >= 0.25 { return ("A", 3) }
        if ratio >= 0.10 { return ("B", 2) }
        return ("C", 1)
    }

    private static func teamLabel(_ index: Int) -> String {
        switch index {
        case 0: return "红队"
        case 1: return "蓝队"
        default: return "黄队"
        }
    }

    private mutating func finalizeBattle(_ battle: inout AutoChessBattleState, timedOut: Bool) {
        guard !battle.finished else { return }
        battle.finished = true
        battle.timedOut = timedOut

        let allFailed = !battle.lanes.isEmpty && battle.lanes.allSatisfy(\.failed)
        let soloIncomplete = battle.lanes.count == 1 && !battle.lanes[0].completed
        let didFail = timedOut || allFailed || soloIncomplete
        battle.defeated = didFail

        let challengeTarget = state.config.resolvedPostBattleQuizTargetScore
        battle.postBattleChallenge = AutoChessPostBattleChallenge(
            mode: didFail ? .revive : .bonusReward,
            accumulatedScore: 0,
            targetScore: challengeTarget,
            completed: false,
            questionsAnswered: 0,
            rewardSummary: nil
        )

        if didFail {
            battle.clearGrade = "F"
            battle.winningTeamIndex = nil
            battle.timeBonusPoints = [:]
            return
        }

        let eval = Self.timeGradeAndBonus(remaining: battle.timeRemaining, limit: battle.timeLimit, timedOut: false)
        battle.clearGrade = eval.grade

        let winnerTeam: Int?
        if let firstFin = battle.firstFinishTeam {
            winnerTeam = firstFin
        } else if battle.lanes.count == 1 {
            winnerTeam = battle.lanes[0].damageByTeam.max(by: { $0.value < $1.value })?.key ?? battle.lanes[0].teamIndices.first
        } else {
            winnerTeam = battle.lanes
                .max(by: { $0.progressFraction < $1.progressFraction })?
                .teamIndices.first
        }
        battle.winningTeamIndex = winnerTeam

        // Award remaining-time speed bonus points directly to heroes & team totals!
        var bonusByTeam: [Int: Int] = [:]
        if eval.bonus > 0 {
            if state.config.mode.isTeamMode {
                for t in activeTeamIndices {
                    let teamPts = (t == winnerTeam) ? eval.bonus : max(1, eval.bonus / 2)
                    bonusByTeam[t] = teamPts
                    state.teamBonusScores[t, default: 0] += teamPts
                    for hero in state.heroes where hero.teamIndex == t {
                        _ = grantScore(to: hero.id, amount: max(1, teamPts / 2))
                    }
                }
            } else {
                bonusByTeam[0] = eval.bonus
                for hero in state.heroes {
                    _ = grantScore(to: hero.id, amount: eval.bonus)
                }
            }
        }
        battle.timeBonusPoints = bonusByTeam

        state.clearedStages = max(state.clearedStages, battle.stage)
        if state.currentStage < state.config.totalStages {
            state.currentStage = battle.stage + 1
        }
        // Keep the persistent original random map, reset the combined roll counter, and replenish +2 AP per team!
        prepareMapAfterBattle()
    }

    // MARK: - Customizable Shield-Break & Post-Battle Quiz Controls

    public mutating func setShieldQuizTarget(_ target: Int, laneIndex: Int? = nil) {
        let clamped = min(60, max(2, target))
        state.config.shieldQuizTargetScore = clamped
        if var battle = state.activeBattle {
            for i in battle.lanes.indices {
                if let laneIndex, battle.lanes[i].laneIndex != laneIndex { continue }
                if !battle.lanes[i].completed && !battle.lanes[i].failed {
                    battle.lanes[i].shieldQuizTarget = clamped
                }
            }
            state.activeBattle = battle
        }
    }

    public mutating func setPostBattleQuizTarget(_ target: Int) {
        let clamped = min(60, max(2, target))
        state.config.postBattleQuizTargetScore = clamped
        if var battle = state.activeBattle, var challenge = battle.postBattleChallenge, !challenge.completed {
            challenge.targetScore = clamped
            battle.postBattleChallenge = challenge
            state.activeBattle = battle
        }
    }

    public mutating func setQuizQuestionSeconds(_ seconds: Int) {
        state.config.quizQuestionSeconds = min(120, max(3, seconds))
    }

    public mutating func abandonFailedBattle(now: Date = Date()) {
        if state.activeBattle?.defeated == true {
            state.activeBattle = nil
            prepareMapAfterBattle()
            state.updatedAt = now
        }
    }

    @discardableResult
    public mutating func resolvePostBattleQuiz(
        answers: [(studentID: String, correct: Bool)],
        stars: Int,
        catalog: GameCatalog,
        firstCorrectID: String? = nil,
        prompt: String? = nil,
        now: Date = Date()
    ) throws -> AutoChessPostBattleQuizOutcome {
        guard var battle = state.activeBattle, battle.finished,
              var challenge = battle.postBattleChallenge else {
            throw GameError("当前没有可作答的战后挑战。")
        }

        var scoreAwards: [String: Int] = [:]
        let correctAnswers = answers.filter(\.correct)
        for entry in answers {
            var hs = battle.heroStats[entry.studentID] ?? AutoChessHeroBattleStats(studentID: entry.studentID)
            hs.quizAnswered += 1
            if entry.correct { hs.quizCorrect += 1 }
            battle.heroStats[entry.studentID] = hs
            if entry.correct {
                let before = state.heroes.first(where: { $0.id == entry.studentID })?.personalScore ?? 0
                _ = recordAnswer(studentID: entry.studentID, kind: .quiz(stars: stars), catalog: catalog, now: now)
                let after = state.heroes.first(where: { $0.id == entry.studentID })?.personalScore ?? 0
                scoreAwards[entry.studentID, default: 0] += max(0, after - before)
            }
        }

        let verifiedFirst = firstCorrectID.flatMap { id in
            correctAnswers.contains(where: { $0.studentID == id }) ? id : nil
        }
        if let verifiedFirst {
            _ = awardFirstCorrectBonus(studentID: verifiedFirst, prompt: prompt, now: now)
            scoreAwards[verifiedFirst, default: 0] += AutoChessFirstCorrectBonus.score
        }

        challenge.questionsAnswered += 1
        let questionPassed = !correctAnswers.isEmpty
        let gained = questionPassed ? max(AutoChessAnswerKind.quiz(stars: stars).scoreValue, scoreAwards.values.reduce(0, +)) : 0
        challenge.accumulatedScore += gained

        var bonusEvents: [AutoChessPrepEvent] = []
        var revived = false
        var thresholdReached = false

        if !challenge.completed && challenge.accumulatedScore >= challenge.targetScore {
            thresholdReached = true
            challenge.completed = true
            switch challenge.mode {
            case .revive:
                revived = true
                battle.finished = false
                battle.timedOut = false
                battle.defeated = false
                battle.clearGrade = nil
                battle.timeRemaining = max(battle.timeRemaining, 35.0)
                for idx in battle.lanes.indices where !battle.lanes[idx].completed {
                    battle.lanes[idx].failed = false
                    battle.lanes[idx].shieldActive = false
                    battle.lanes[idx].moraleBoostRemaining = max(battle.lanes[idx].moraleBoostRemaining, 8.0)
                    for (hid, var vital) in battle.lanes[idx].heroVitals {
                        if let hIdx = state.heroes.firstIndex(where: { $0.id == hid }) {
                            state.heroes[hIdx].rageMark = false
                            state.heroes[hIdx].batteries = min(3, state.heroes[hIdx].batteries + 1)
                            let syn = activeSynergies(forTeam: state.heroes[hIdx].teamIndex)
                            let stats = heroCombatStats(for: state.heroes[hIdx], synergies: syn, catalog: catalog)
                            vital.shield = max(vital.shield, stats.startShield)
                        }
                        vital.hp = vital.maxHP
                        vital.alive = true
                        vital.rageMark = false
                        battle.lanes[idx].heroVitals[hid] = vital
                        if var pos = battle.lanes[idx].unitPositions[hid] {
                            pos.depthX = pos.row.deployDepth
                            pos.engaged = !pos.isMelee && (battle.lanes[idx].enemyFrontX - pos.depthX) <= pos.attackRange
                            pos.traveledSinceContact = 0
                            pos.motion = pos.engaged ? .holding : .advancing
                            battle.lanes[idx].unitPositions[hid] = pos
                        }
                    }
                    for (mid, cap) in battle.lanes[idx].minionMaxHP {
                        battle.lanes[idx].minionHP[mid] = max(8, cap)
                        let key = mid.uuidString
                        if var pos = battle.lanes[idx].unitPositions[key] {
                            pos.depthX = pos.row.deployDepth
                            pos.engaged = !pos.isMelee && (battle.lanes[idx].enemyFrontX - pos.depthX) <= pos.attackRange
                            pos.traveledSinceContact = 0
                            pos.motion = pos.engaged ? .holding : .advancing
                            battle.lanes[idx].unitPositions[key] = pos
                        }
                    }
                }
                challenge.rewardSummary = "全员满血复活 · +35s · +1⚡狂暴"
                battle.postBattleChallenge = nil

            case .bonusReward:
                let tier = challenge.rewardTier
                let preferredIDs = correctAnswers.map(\.studentID)
                let fallbackIDs = state.heroes.map(\.id)
                let recipientPool = preferredIDs.isEmpty ? fallbackIDs : (preferredIDs + fallbackIDs.filter { !preferredIDs.contains($0) })
                let scoreBonus: Int
                let gearPool: [String]
                let gearCount: Int
                let minionStar: Int
                switch tier {
                case .light:
                    scoreBonus = 2
                    gearPool = ["greatSword", "runeArmor", "actionRing", "frostWand", "oakHammer"]
                    gearCount = 1
                    minionStar = 0
                case .standard:
                    scoreBonus = 3
                    gearPool = ["starlightBlade", "starlightArmor", "emberStaff", "galeLongbow", "mithrilPlate"]
                    gearCount = 1
                    minionStar = 2
                case .grand:
                    scoreBonus = 4
                    gearPool = ["dragonFangSword", "dragonArmor", "aegisLance", "sunbreakerBlade", "phoenixFeatherRobe"]
                    gearCount = 2
                    minionStar = 2
                case .mythic:
                    scoreBonus = 5
                    gearPool = ["astralCodex", "astralArmor", "astralCharm", "astralGreatbow", "dragonFangSword", "aegisLance"]
                    gearCount = 2
                    minionStar = 3
                }
                let validGear = gearPool.filter { (try? catalog.item($0)) != nil }
                for hIdx in state.heroes.indices {
                    let hid = state.heroes[hIdx].id
                    bonusEvents.append(contentsOf: grantScore(to: hid, amount: scoreBonus))
                    if tier == .light {
                        state.heroes[hIdx].forgeLevels[.weapon, default: 0] += 1
                    }
                }
                for g in 0..<min(gearCount, recipientPool.count) where !validGear.isEmpty {
                    let sid = recipientPool[g]
                    let picked = validGear[nextInt(validGear.count)]
                    if let ev = try? equipOrForge(studentID: sid, itemID: picked, catalog: catalog) {
                        bonusEvents.append(contentsOf: ev)
                    }
                }
                if minionStar > 0, let leadID = recipientPool.first {
                    let species: String
                    if tier == .mythic {
                        let t3 = AutoChessFaction.allCases.flatMap { $0.minionTiers.t3 }
                        species = t3[nextInt(max(1, t3.count))]
                    } else if tier == .grand {
                        let t2 = AutoChessFaction.allCases.flatMap { $0.minionTiers.t2 }
                        species = t2[nextInt(max(1, t2.count))]
                    } else {
                        species = draftMinionSpecies(for: leadID)
                    }
                    bonusEvents.append(contentsOf: grantMinion(to: leadID, species: species, star: minionStar, replaceWeakerIfHigher: true))
                }
                challenge.rewardSummary = "\(tier.title) · \(tier.rewardPreview)"
                battle.postBattleChallenge = challenge
            }
        } else {
            battle.postBattleChallenge = challenge
        }

        state.activeBattle = battle
        state.updatedAt = now
        return AutoChessPostBattleQuizOutcome(
            mode: challenge.mode,
            questionPassed: questionPassed,
            gainedScore: gained,
            accumulatedScore: challenge.accumulatedScore,
            targetScore: challenge.targetScore,
            thresholdReached: thresholdReached,
            revived: revived,
            bonusEvents: bonusEvents,
            scoreAwards: scoreAwards,
            rewardSummary: challenge.rewardSummary,
            firstCorrectStudentID: verifiedFirst
        )
    }

    // MARK: - Intermission 4-Tier Prize Wheel

    public mutating func wheelPool(
        for tier: AutoChessWheelTier,
        studentID: String,
        catalog: GameCatalog
    ) -> [AutoChessWheelPoolEntry] {
        switch tier {
        case .bronze:
            let species = draftMinionSpecies(for: studentID)
            return [
                AutoChessWheelPoolEntry(title: "个人积分 +4", weight: 30, kind: .score(4)),
                AutoChessWheelPoolEntry(title: "空降 1★ 可合星跟班", weight: 30, kind: .minion(species: species, star: 1)),
                AutoChessWheelPoolEntry(title: "武器自动锻造 +2", weight: 22, kind: .weaponForge(2)),
                AutoChessWheelPoolEntry(title: "大招电池 +2⚡", weight: 18, kind: .batteries(2))
            ]

        case .silver:
            let species = draftMinionSpecies(for: studentID)
            let gear = ["greatSword", "runeArmor", "actionRing", "galeLongbow", "oakHammer", "starlightBlade"]
                .filter { (try? catalog.item($0)) != nil }
            let pickedGear = gear[nextInt(max(1, gear.count))]
            let blessing: AutoChessTeamBlessing = nextInt(2) == 0 ? .silverAttackSpeed : .silverShield
            return [
                AutoChessWheelPoolEntry(title: "个人积分 +8", weight: 25, kind: .score(8)),
                AutoChessWheelPoolEntry(title: "空降 2★ 精英跟班", weight: 28, kind: .minion(species: species, star: 2)),
                AutoChessWheelPoolEntry(title: "自动穿戴稀有/史诗装", weight: 25, kind: .equipment(itemID: pickedGear)),
                AutoChessWheelPoolEntry(title: blessing.title, weight: 22, kind: .teamBlessing(blessing))
            ]

        case .gold:
            let hero = state.heroes.first(where: { $0.id == studentID })
            let topFaction = activeSynergies(forTeam: hero?.teamIndex ?? 0).first?.faction ?? .flame
            let t2Pool = topFaction.minionTiers.t2
            let t2Species = t2Pool[nextInt(t2Pool.count)]
            let epicSetGear = ["starlightBlade", "starlightArmor", "starlightCharm", "emberStaff", "emberArmor", "emberCharm"]
                .filter { (try? catalog.item($0)) != nil }
            let pickedEpic = epicSetGear[nextInt(max(1, epicSetGear.count))]
            let goldBlessings: [AutoChessTeamBlessing] = [.goldLightningChain, .goldAnswerSlime, .goldCritSplash]
            let pickedBlessing = goldBlessings[nextInt(goldBlessings.count)]
            return [
                AutoChessWheelPoolEntry(title: "个人积分 +15", weight: 20, kind: .score(15)),
                AutoChessWheelPoolEntry(title: "主英雄升星进化 +1 阶", weight: 22, kind: .heroStarBoost),
                AutoChessWheelPoolEntry(title: "空降 2★ 稀有战将跟班", weight: 20, kind: .minion(species: t2Species, star: 2)),
                AutoChessWheelPoolEntry(title: "史诗套装自动穿戴", weight: 20, kind: .equipment(itemID: pickedEpic)),
                AutoChessWheelPoolEntry(title: pickedBlessing.title, weight: 18, kind: .teamBlessing(pickedBlessing))
            ]

        case .astral:
            let t3All = AutoChessFaction.allCases.flatMap { $0.minionTiers.t3 }
            let t3Species = t3All[nextInt(t3All.count)]
            let astralGear = ["astralCodex", "astralArmor", "astralCharm", "astralGreatbow", "dragonFangSword", "aegisLance"]
                .filter { (try? catalog.item($0)) != nil }
            let pickedAstral = astralGear[nextInt(max(1, astralGear.count))]
            let blessing: AutoChessTeamBlessing = nextInt(2) == 0 ? .prismaticDoubleUlt : .prismaticAwakenNextBattle
            return [
                AutoChessWheelPoolEntry(title: "个人积分 +25", weight: 20, kind: .score(25)),
                AutoChessWheelPoolEntry(title: "空降 3★ 传奇王牌巨兽", weight: 28, kind: .minion(species: t3Species, star: 3)),
                AutoChessWheelPoolEntry(title: "传说·星穹神装自动穿戴", weight: 28, kind: .equipment(itemID: pickedAstral)),
                AutoChessWheelPoolEntry(title: blessing.title, weight: 24, kind: .teamBlessing(blessing))
            ]
        }
    }

    /// Spins the wheel for `studentID` at `tier` and immediately auto-applies the reward with zero popups.
    @discardableResult
    public mutating func spinWheel(
        for studentID: String,
        tier: AutoChessWheelTier,
        catalog: GameCatalog,
        now: Date = Date()
    ) throws -> AutoChessWheelResult {
        guard state.heroes.contains(where: { $0.id == studentID }) else {
            throw GameError("找不到学生：\(studentID)")
        }
        let pool = wheelPool(for: tier, studentID: studentID, catalog: catalog)
        let totalWeight = pool.reduce(0) { $0 + max(0, $1.weight) }
        var roll = nextInt(max(1, totalWeight))
        var chosen = pool[pool.count - 1]
        for entry in pool {
            if roll < entry.weight { chosen = entry; break }
            roll -= entry.weight
        }
        let prepEvents = try applyWheelReward(chosen.kind, to: studentID, catalog: catalog, now: now)
        return AutoChessWheelResult(
            studentID: studentID,
            tier: tier,
            title: chosen.title,
            reward: chosen.kind,
            prepEvents: prepEvents
        )
    }

    /// Applies a specific wheel reward directly to `studentID` (useful for deterministic tests and UI).
    @discardableResult
    public mutating func applyWheelReward(
        _ reward: AutoChessWheelRewardKind,
        to studentID: String,
        catalog: GameCatalog,
        now: Date = Date()
    ) throws -> [AutoChessPrepEvent] {
        guard let heroIdx = state.heroes.firstIndex(where: { $0.id == studentID }) else {
            throw GameError("找不到学生：\(studentID)")
        }
        var events: [AutoChessPrepEvent] = []
        let teamIndex = state.heroes[heroIdx].teamIndex

        switch reward {
        case .score(let amount):
            events.append(contentsOf: grantScore(to: studentID, amount: amount))

        case .minion(let species, let star):
            events.append(contentsOf: grantMinion(to: studentID, species: species, star: star, replaceWeakerIfHigher: true))

        case .weaponForge(let levels):
            state.heroes[heroIdx].forgeLevels[.weapon, default: 0] += max(1, levels)
            let hero = state.heroes[heroIdx]
            let ev = AutoChessPrepEvent(
                id: nextDeterministicUUID(),
                phase: .gearAndSynergy,
                studentID: studentID,
                teamIndex: hero.teamIndex,
                kind: .gearForged,
                summary: "\(hero.name) 武器锻造 +\(hero.forgeLevels[.weapon, default: 0])",
                itemID: hero.equipped[.weapon],
                slot: .weapon,
                amount: hero.forgeLevels[.weapon, default: 0]
            )
            state.pendingPrepQueue.append(ev)
            events.append(ev)

        case .batteries(let count):
            state.heroes[heroIdx].batteries = min(3, state.heroes[heroIdx].batteries + max(1, count))

        case .equipment(let itemID):
            events.append(contentsOf: try equipOrForge(studentID: studentID, itemID: itemID, catalog: catalog))

        case .heroStarBoost:
            var hero = state.heroes[heroIdx]
            if hero.star < 5 {
                let targetXP = starThresholds[hero.star]
                hero.xp = max(hero.xp, targetXP)
                events.append(contentsOf: applyHeroProgression(&hero))
            } else {
                hero.xp += resonanceStep
                events.append(contentsOf: applyHeroProgression(&hero))
            }
            state.heroes[heroIdx] = hero
            events.append(contentsOf: checkPersonalGoal(studentID: studentID))

        case .teamBlessing(let blessing):
            let effectiveTeam = state.config.mode.isTeamMode ? teamIndex : 0
            if !state.teamBlessings[effectiveTeam, default: []].contains(blessing) {
                state.teamBlessings[effectiveTeam, default: []].append(blessing)
            }
            let ev = AutoChessPrepEvent(
                id: nextDeterministicUUID(),
                phase: .gearAndSynergy,
                studentID: studentID,
                teamIndex: effectiveTeam,
                kind: .wheelBlessing,
                summary: blessing.title
            )
            state.pendingPrepQueue.append(ev)
            events.append(ev)
        }

        state.updatedAt = now
        return events
    }

    // MARK: - GM Console Edits

    public mutating func gmSetHeroProfile(
        studentID: String,
        name: String? = nil,
        classID: String? = nil,
        teamIndex: Int? = nil,
        catalog: GameCatalog,
        now: Date = Date()
    ) throws {
        guard let idx = state.heroes.firstIndex(where: { $0.id == studentID }) else {
            throw GameError("找不到学生：\(studentID)")
        }
        if let name {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { throw GameError("学生姓名不能为空。") }
            state.heroes[idx].name = String(trimmed.prefix(24))
        }
        if let classID {
            _ = try catalog.playerClass(classID)
            state.heroes[idx].classID = classID
        }
        if let teamIndex, state.config.mode.isTeamMode {
            let clamped = min(state.config.mode.teamCount - 1, max(0, teamIndex))
            state.heroes[idx].teamIndex = clamped
        }
        for t in activeTeamIndices {
            _ = checkAndRecordSynergyUpgrades(teamIndex: t)
        }
        state.updatedAt = now
    }

    public mutating func gmSetHeroResources(
        studentID: String,
        personalScore: Int? = nil,
        syncTeamScoreDelta: Bool = true,
        star: Int? = nil,
        xp: Int? = nil,
        resonance: Int? = nil,
        batteries: Int? = nil,
        eggProgress: Double? = nil,
        rageMark: Bool? = nil,
        reachedPersonalGoal: Bool? = nil,
        now: Date = Date()
    ) {
        guard let idx = state.heroes.firstIndex(where: { $0.id == studentID }) else { return }
        var hero = state.heroes[idx]

        if let personalScore {
            let nextScore = max(0, min(99999, personalScore))
            let delta = nextScore - hero.personalScore
            hero.personalScore = nextScore
            if syncTeamScoreDelta && state.config.mode.isTeamMode && delta != 0 {
                let ratio = teamCompensationRatio(for: hero.teamIndex)
                let updated = state.teamScoreFractions[hero.teamIndex, default: 0] + Double(delta) * ratio
                state.teamScoreFractions[hero.teamIndex] = max(0, updated)
            }
        }

        if let star {
            let clampedStar = min(5, max(1, star))
            hero.star = clampedStar
            let thresholds = starThresholds
            let floorXP = thresholds[clampedStar - 1]
            let ceilingXP = clampedStar < 5 ? max(floorXP, thresholds[clampedStar] - 1) : Int.max
            if xp == nil {
                if hero.xp < floorXP || hero.xp > ceilingXP {
                    hero.xp = floorXP
                    hero.xpFraction = 0
                }
                if clampedStar < 5 {
                    hero.resonance = 0
                }
            }
        }

        if let xp {
            hero.xp = max(0, min(99999, xp))
            hero.xpFraction = 0
            if star == nil {
                let thresholds = starThresholds
                var computedStar = 1
                for s in 2...5 where hero.xp >= thresholds[s - 1] {
                    computedStar = s
                }
                hero.star = computedStar
                if computedStar < 5 {
                    hero.resonance = 0
                } else if resonance == nil {
                    hero.resonance = max(0, (hero.xp - thresholds[4]) / resonanceStep)
                }
            }
        }

        if let resonance {
            let clampedRes = max(0, min(99, resonance))
            hero.resonance = hero.star >= 5 ? clampedRes : 0
            if hero.star >= 5 && xp == nil {
                let targetXP = starThresholds[4] + clampedRes * resonanceStep
                hero.xp = max(hero.xp, targetXP)
            }
        }

        if let batteries {
            hero.batteries = min(3, max(0, batteries))
        }
        if let eggProgress {
            hero.eggProgress = max(0, eggProgress)
        }
        if let rageMark {
            hero.rageMark = rageMark
        }
        if let reachedPersonalGoal {
            hero.reachedPersonalGoal = reachedPersonalGoal
        }

        state.heroes[idx] = hero
        if reachedPersonalGoal == nil {
            _ = checkPersonalGoal(studentID: studentID)
        }
        state.updatedAt = now
    }

    @discardableResult
    public mutating func gmAddMinion(
        studentID: String,
        species: String,
        star: Int = 1,
        now: Date = Date()
    ) -> [AutoChessPrepEvent] {
        let events = grantMinion(to: studentID, species: species, star: min(3, max(1, star)), replaceWeakerIfHigher: true)
        state.updatedAt = now
        return events
    }

    public mutating func gmAdjustMinion(
        studentID: String,
        minionID: UUID,
        star: Int? = nil,
        enhanceLevel: Int? = nil,
        remove: Bool = false,
        now: Date = Date()
    ) {
        guard let hIdx = state.heroes.firstIndex(where: { $0.id == studentID }),
              let mIdx = state.heroes[hIdx].minions.firstIndex(where: { $0.id == minionID }) else { return }
        if remove {
            state.heroes[hIdx].minions.remove(at: mIdx)
        } else {
            if let star {
                state.heroes[hIdx].minions[mIdx].star = min(3, max(1, star))
            }
            if let enhanceLevel {
                state.heroes[hIdx].minions[mIdx].enhanceLevel = min(50, max(0, enhanceLevel))
            }
        }
        state.updatedAt = now
    }

    public mutating func gmSetEquipment(
        studentID: String,
        slot: ItemSlot,
        itemID: String?,
        forgeLevel: Int? = nil,
        catalog: GameCatalog,
        now: Date = Date()
    ) throws {
        guard let hIdx = state.heroes.firstIndex(where: { $0.id == studentID }) else {
            throw GameError("找不到学生：\(studentID)")
        }
        if let itemID, !itemID.isEmpty {
            let def = try catalog.item(itemID)
            guard def.kind == .equipment, def.slot == slot else {
                throw GameError("该装备不属于此槽位：\(def.name)")
            }
            state.heroes[hIdx].equipped[slot] = itemID
        } else {
            state.heroes[hIdx].equipped.removeValue(forKey: slot)
        }
        if let forgeLevel {
            state.heroes[hIdx].forgeLevels[slot] = min(99, max(0, forgeLevel))
        }
        state.updatedAt = now
    }

    public mutating func gmSetTeamState(
        teamIndex: Int,
        bonusScore: Int? = nil,
        synergyCharges: Int? = nil,
        blessings: [AutoChessTeamBlessing]? = nil,
        now: Date = Date()
    ) {
        let effectiveTeam = state.config.mode.isTeamMode ? min(state.config.mode.teamCount - 1, max(0, teamIndex)) : 0
        if let bonusScore {
            state.teamBonusScores[effectiveTeam] = max(-999, min(9999, bonusScore))
        }
        if let synergyCharges {
            state.teamSynergyCharges[effectiveTeam] = max(0, min(99, synergyCharges))
        }
        if let blessings {
            state.teamBlessings[effectiveTeam] = blessings
        }
        _ = checkAndRecordSynergyUpgrades(teamIndex: effectiveTeam)
        state.updatedAt = now
    }

    public mutating func gmSetMatchSettings(
        currentStage: Int? = nil,
        targetScore: Int? = nil,
        difficulty: GameDifficulty? = nil,
        mapTheme: MeadowMapTheme? = nil,
        now: Date = Date()
    ) {
        if let currentStage {
            let clamped = min(state.config.totalStages, max(1, currentStage))
            state.currentStage = clamped
            state.clearedStages = min(state.clearedStages, max(0, clamped - 1))
        }
        if let targetScore {
            let clamped = min(500, max(40, targetScore))
            state.config.targetScore = clamped
            if case .soloTarget(_, let perStudent) = state.config.mode {
                state.config.mode = .soloTarget(goalScore: clamped, perStudentGoal: perStudent)
            }
        }
        if let difficulty {
            state.config.difficulty = difficulty
        }
        let themeChanged = mapTheme != nil && mapTheme != state.config.mapTheme
        if let mapTheme {
            state.config.mapTheme = mapTheme
        }
        ensureMapBoard(forceRebuild: themeChanged)
        state.updatedAt = now
    }

    // MARK: - Original Random Meadow World Map, Team Action Points & Combined Roll Battle Trigger

    /// Default combined dice rolls across all teams needed to trigger the all-team battle stage.
    public var defaultRollsToTriggerBattle: Int {
        guard state.config.mode.isTeamMode else { return 3 }
        return max(4, activeTeamIndices.count * 2)
    }

    /// Credits a team's Action Point gauge (`+1` AP per 2 classroom points earned, capped at `maxActionPoints`).
    @discardableResult
    public mutating func creditTeamActionPointProgress(teamIndex: Int, points: Int) -> Int {
        guard points > 0, var board = state.mapBoard else { return 0 }
        let key = state.config.mode.isTeamMode ? teamIndex : 0
        guard var prog = board.teamProgress[key] else { return 0 }
        prog.actionPointProgress += points
        var gained = 0
        while prog.actionPointProgress >= 2 {
            prog.actionPointProgress -= 2
            if prog.actionPoints < AutoChessTeamMapProgress.maxActionPoints {
                prog.actionPoints += 1
                gained += 1
            }
        }
        board.teamProgress[key] = prog
        state.mapBoard = board
        return gained
    }

    /// Directly grants (or deducts) Action Points for a team on the random world map (used by teacher bar & GM console).
    @discardableResult
    public mutating func grantActionPoints(toTeam teamIndex: Int, amount: Int = 1, now: Date = Date()) -> Int {
        ensureMapBoard(now: now)
        guard var board = state.mapBoard else { return 0 }
        let key = state.config.mode.isTeamMode ? teamIndex : 0
        guard var prog = board.teamProgress[key] else { return 0 }
        prog.actionPoints = min(AutoChessTeamMapProgress.maxActionPoints, max(0, prog.actionPoints + amount))
        board.teamProgress[key] = prog
        state.mapBoard = board
        state.updatedAt = now
        return prog.actionPoints
    }

    /// Sets a team's exact Action Points (used by GM console).
    public mutating func gmSetTeamActionPoints(teamIndex: Int, value: Int, now: Date = Date()) {
        ensureMapBoard(now: now)
        guard var board = state.mapBoard else { return }
        let key = state.config.mode.isTeamMode ? teamIndex : 0
        guard var prog = board.teamProgress[key] else { return }
        prog.actionPoints = min(AutoChessTeamMapProgress.maxActionPoints, max(0, value))
        board.teamProgress[key] = prog
        state.mapBoard = board
        state.updatedAt = now
    }

    /// Generates a brand-new original random map seed while preserving each team's Action Points, milestones & roll count.
    public mutating func rerollRandomMap(now: Date = Date()) {
        let nextSeed = nextRandom() | 1
        ensureMapBoard(forceRebuild: true, customSeed: nextSeed, preserveCycleRolls: true, now: now)
    }

    /// Resets the combined roll counter after a battle finishes, replenishes `+2` AP per team, and keeps the persistent random map
    /// (auto-refreshing to a fresh random map only if nearly every landmark has already been explored).
    public mutating func prepareMapAfterBattle(now: Date = Date()) {
        ensureMapBoard(now: now)
        guard var board = state.mapBoard else { return }
        board.stage = state.currentStage
        board.rollsInCurrentCycle = 0
        board.rollsToTriggerBattle = defaultRollsToTriggerBattle
        board.teamRollCounts = [:]
        board.readyForBattle = false
        board.pendingSkill = nil

        for t in activeTeamIndices {
            if var prog = board.teamProgress[t] {
                prog.actionPoints = min(AutoChessTeamMapProgress.maxActionPoints, prog.actionPoints + 2)
                prog.waitingAtGateStage = nil
                prog.pendingBranchChoices = []
                prog.remainingStepsAfterFork = 0
                board.teamProgress[t] = prog
            }
        }

        let explorable = board.nodes.filter { $0.kind != .camp }
        let allVisited = Set(board.teamProgress.values.flatMap(\.visitedNodeIDs))
        let visitedCount = explorable.filter { allVisited.contains($0.id) }.count
        state.mapBoard = board
        state.updatedAt = now

        if !explorable.isEmpty && Double(visitedCount) / Double(explorable.count) >= 0.85 {
            let freshSeed = nextRandom() | 1
            ensureMapBoard(forceRebuild: true, customSeed: freshSeed, preserveCycleRolls: false, now: now)
        }
    }

    /// Ensures `state.mapBoard` holds a genuine original `GeneratedMeadowMap` (`RandomMap.swift`) with organic roads & 100+ props.
    public mutating func ensureMapBoard(
        forceRebuild: Bool = false,
        customSeed: UInt64? = nil,
        preserveCycleRolls: Bool = false,
        now: Date = Date()
    ) {
        let stage = state.currentStage
        if !forceRebuild,
           let existing = state.mapBoard,
           existing.generatedMap != nil,
           !existing.nodes.isEmpty {
            if existing.stage != stage {
                state.mapBoard?.stage = stage
            }
            return
        }

        let teams = activeTeamIndices
        let teamCount = state.config.mode.isTeamMode ? teams.count : 1
        let theme = state.config.resolvedMapTheme
        let baseSeed = customSeed ?? ((state.config.seed ^ 0xA17C_4E55_1234_5678) | 1)

        // Build a genuine original Meadow / Sky Island random map via `MeadowMapGenerator.generate`!
        let totalNodes: Int = teamCount == 1 ? 9 : (teamCount == 2 ? 10 : 12)
        var mapCfg = MeadowMapConfiguration()
        mapCfg.seed = baseSeed
        mapCfg.total = totalNodes
        mapCfg.combat = teamCount >= 3 ? 3 : 2
        mapCfg.boss = 1
        mapCfg.reward = 3
        mapCfg.empty = max(0, totalNodes - 1 - mapCfg.combat - mapCfg.boss - mapCfg.reward)
        mapCfg.extraRoads = 2
        mapCfg.minimumBossHops = 2
        mapCfg.decorationCount = 100
        mapCfg.starts = teamCount
        mapCfg.theme = theme

        var generated: GeneratedMeadowMap?
        for offset in 0..<12 {
            mapCfg.seed = baseSeed &+ UInt64(offset) &* 7919
            if let g = try? MeadowMapGenerator.generate(mapCfg) {
                generated = g
                break
            }
        }
        guard let gMap = generated else { return }

        // Build undirected adjacency list directly from `gMap.roads`.
        var adjacency: [Int: [Int]] = [:]
        var edges: [AutoChessMapEdge] = []
        for road in gMap.roads {
            adjacency[road.from, default: []].append(road.to)
            adjacency[road.to, default: []].append(road.from)
            edges.append(AutoChessMapEdge(fromID: road.from, toID: road.to, lane: 0))
        }

        let rewardCycle: [AutoChessMapNodeKind] = [.treasure, .forge, .caravan]
        let emptyCycle: [AutoChessMapNodeKind] = [.shrine, .pavilion, .waystone]
        var rewardCursor = 0
        var emptyCursor = 0
        var startNodes: [Int] = []

        var nodes: [AutoChessMapNode] = []
        for raw in gMap.map.nodes.sorted(by: { $0.id < $1.id }) {
            let kind: AutoChessMapNodeKind
            let title: String
            var lane = 0
            switch raw.kind {
            case .start:
                let idx = startNodes.count
                startNodes.append(raw.id)
                lane = idx
                kind = .camp
                title = state.config.mode.isTeamMode
                    ? "\(Self.teamLabel(teams[min(idx, max(0, teams.count - 1))]))大营"
                    : "出发大营"
            case .reward:
                kind = rewardCycle[rewardCursor % rewardCycle.count]
                rewardCursor += 1
                title = kind.shortTitle
            case .empty:
                kind = emptyCycle[emptyCursor % emptyCycle.count]
                emptyCursor += 1
                title = kind.shortTitle
            case .combat:
                kind = .battleGate
                title = kind.shortTitle
            case .boss:
                kind = .showdownGate
                title = kind.shortTitle
            }
            let wx = raw.x * 1280.0
            let wy = raw.y * gMap.coordinateHeight
            let neighbors = adjacency[raw.id, default: []].sorted()
            nodes.append(AutoChessMapNode(
                id: raw.id,
                lane: lane,
                stage: stage,
                depth: 0,
                branch: 0,
                kind: kind,
                title: title,
                x: wx,
                y: wy,
                nextIDs: neighbors
            ))
        }

        let prevBoard = state.mapBoard
        let prevProgress = prevBoard?.teamProgress ?? [:]
        var nextProgress: [Int: AutoChessTeamMapProgress] = [:]
        for (idx, teamID) in teams.enumerated() {
            let startID = idx < startNodes.count ? startNodes[idx] : (nodes.first?.id ?? 0)
            let old = prevProgress[teamID]
            nextProgress[teamID] = AutoChessTeamMapProgress(
                teamIndex: teamID,
                currentNodeID: startID,
                previousNodeID: nil,
                visitedNodeIDs: [startID],
                actionPoints: old?.actionPoints ?? 2,
                actionPointProgress: old?.actionPointProgress ?? 0,
                totalSteps: old?.totalSteps ?? 0,
                nextMilestoneSteps: old?.nextMilestoneSteps ?? 4,
                milestonesClaimed: old?.milestonesClaimed ?? 0,
                waitingAtGateStage: nil,
                pendingBranchChoices: [],
                remainingStepsAfterFork: 0,
                pendingPrecisionDouble: false,
                pendingSkillOnArrival: nil,
                pendingDiceSlow: old?.pendingDiceSlow ?? false,
                pendingOpeningFreeze: old?.pendingOpeningFreeze ?? false,
                pendingOpeningMorale: old?.pendingOpeningMorale ?? false,
                pendingOpeningBonusMob: old?.pendingOpeningBonusMob ?? false,
                pendingFreeGadget: old?.pendingFreeGadget ?? false
            )
        }

        let targetRolls = defaultRollsToTriggerBattle
        let keptRolls = preserveCycleRolls ? (prevBoard?.rollsInCurrentCycle ?? 0) : 0
        let keptTeamRolls = preserveCycleRolls ? (prevBoard?.teamRollCounts ?? [:]) : [:]

        state.mapBoard = AutoChessMapBoard(
            stage: stage,
            seed: gMap.configuration.seed,
            nodes: nodes,
            edges: edges,
            teamProgress: nextProgress,
            activeTurnTeamIndex: teams.first ?? 0,
            firstArrivalGateAwardedStage: 0,
            generatedMap: gMap,
            rollsInCurrentCycle: keptRolls,
            rollsToTriggerBattle: targetRolls,
            teamRollCounts: keptTeamRolls,
            readyForBattle: keptRolls >= targetRolls
        )
        state.updatedAt = now
    }

    /// Rolls the 6-face expedition die for the chosen team (consuming 1 team Action Point) and advances along the random map.
    @discardableResult
    public mutating func rollMapDice(
        forTeam requestedTeam: Int? = nil,
        forcedFace: AutoChessDiceFace? = nil,
        preferredFirstNodeID: Int? = nil,
        catalog: GameCatalog,
        now: Date = Date()
    ) -> AutoChessDiceRollResult {
        ensureMapBoard(now: now)
        var board = state.mapBoard!
        let teams = activeTeamIndices
        let teamID: Int = {
            if let requestedTeam, teams.contains(requestedTeam) { return requestedTeam }
            if teams.contains(board.activeTurnTeamIndex),
               (board.teamProgress[board.activeTurnTeamIndex]?.actionPoints ?? 0) > 0 {
                return board.activeTurnTeamIndex
            }
            return teams.first(where: { (board.teamProgress[$0]?.actionPoints ?? 0) > 0 }) ?? (teams.first ?? 0)
        }()

        var prog = board.teamProgress[teamID] ?? AutoChessTeamMapProgress(teamIndex: teamID, currentNodeID: board.nodes.first?.id ?? 0)
        let landedCurrent = board.nodes.first(where: { $0.id == prog.currentNodeID }) ?? board.nodes[0]

        // Require at least 1 Action Point to roll!
        guard prog.actionPoints > 0 else {
            let tName = state.config.mode.isTeamMode ? Self.teamLabel(teamID) : "全班"
            let msg = "🦶 \(tName)行动点不足（0点）！发积分或点「+1行动点」即可继续掷骰。"
            board.lastRollSummary = msg
            state.mapBoard = board
            return AutoChessDiceRollResult(
                teamIndex: teamID,
                face: forcedFace ?? .steady2,
                effectiveSteps: 0,
                pathNodeIDs: [prog.currentNodeID],
                landedNode: landedCurrent,
                wonderHighlights: [msg],
                rollsInCycle: board.rollsInCurrentCycle,
                rollsToTriggerBattle: board.rollsToTriggerBattle,
                battleTriggered: false,
                remainingActionPoints: 0,
                insufficientActionPoints: true
            )
        }

        // Spend 1 Action Point & increment the shared expedition roll counter!
        prog.actionPoints -= 1
        board.rollsInCurrentCycle += 1
        board.teamRollCounts[teamID, default: 0] += 1
        if board.rollsInCurrentCycle >= board.rollsToTriggerBattle {
            board.readyForBattle = true
        }

        let rawFace: AutoChessDiceFace
        if let forcedFace {
            rawFace = forcedFace
        } else {
            let faces: [AutoChessDiceFace] = state.config.mode.isTeamMode
                ? [.precision1, .steady2, .stride3, .tailwind4, .buffSkill, .disruptSkill]
                : [.precision1, .steady2, .stride3, .tailwind4, .buffSkill, .buffSkill]
            rawFace = faces[nextInt(faces.count)]
        }

        var effectiveSteps = rawFace.baseSteps
        var slowTriggered = false
        if prog.pendingDiceSlow {
            effectiveSteps = max(1, effectiveSteps - 1)
            prog.pendingDiceSlow = false
            slowTriggered = true
        }

        prog.pendingPrecisionDouble = (rawFace == .precision1)
        if rawFace == .buffSkill {
            prog.pendingSkillOnArrival = AutoChessDiceSkillKind.selfBuffs[nextInt(AutoChessDiceSkillKind.selfBuffs.count)]
        } else if rawFace == .disruptSkill {
            if state.config.mode.isTeamMode {
                prog.pendingSkillOnArrival = AutoChessDiceSkillKind.disruptions[nextInt(AutoChessDiceSkillKind.disruptions.count)]
            } else {
                prog.pendingSkillOnArrival = AutoChessDiceSkillKind.selfBuffs[nextInt(AutoChessDiceSkillKind.selfBuffs.count)]
            }
        } else {
            prog.pendingSkillOnArrival = nil
        }

        board.teamProgress[teamID] = prog
        board.lastDiceFace = rawFace
        board.lastRollTeamIndex = teamID
        state.mapBoard = board

        let validPreferred: Int? = preferredFirstNodeID.flatMap { target in
            landedCurrent.nextIDs.contains(target) ? target : nil
        }
        var result = advanceTeamOnMap(
            teamID: teamID,
            steps: effectiveSteps,
            face: rawFace,
            firstForcedHop: validPreferred,
            allowForkPause: validPreferred == nil,
            catalog: catalog,
            now: now
        )
        if slowTriggered {
            result.wonderHighlights.insert("🧊 受霜冻路障影响，本次骰点 -1（实际前进 \(effectiveSteps) 格）", at: 0)
            result.rewardBadges.insert(AutoChessMapRewardBadge(symbol: "snowflake", label: "-1步", tintHex: 0x67E8F9), at: 0)
        }
        return result
    }

    /// Resolves a paused road junction on the random map by walking toward the selected neighbor node ID.
    @discardableResult
    public mutating func chooseMapBranch(
        teamIndex: Int,
        targetNodeID: Int,
        catalog: GameCatalog,
        now: Date = Date()
    ) -> AutoChessDiceRollResult {
        ensureMapBoard(now: now)
        var board = state.mapBoard!
        let face = board.lastDiceFace ?? .steady2
        var prog = board.teamProgress[teamIndex] ?? AutoChessTeamMapProgress(teamIndex: teamIndex, currentNodeID: board.nodes.first?.id ?? 0)
        let validTarget = prog.pendingBranchChoices.contains(targetNodeID)
            ? targetNodeID
            : (prog.pendingBranchChoices.first ?? targetNodeID)
        let stepsLeft = max(1, prog.remainingStepsAfterFork)
        prog.pendingBranchChoices = []
        prog.remainingStepsAfterFork = 0
        board.teamProgress[teamIndex] = prog
        state.mapBoard = board

        // Max 1 fork pause per dice roll so remaining hops glide smoothly to destination!
        return advanceTeamOnMap(
            teamID: teamIndex,
            steps: stepsLeft,
            face: face,
            firstForcedHop: validTarget,
            allowForkPause: false,
            catalog: catalog,
            now: now
        )
    }

    private mutating func advanceTeamOnMap(
        teamID: Int,
        steps: Int,
        face: AutoChessDiceFace,
        firstForcedHop: Int? = nil,
        allowForkPause: Bool = true,
        catalog: GameCatalog,
        now: Date
    ) -> AutoChessDiceRollResult {
        var board = state.mapBoard!
        let nodeByID = Dictionary(uniqueKeysWithValues: board.nodes.map { ($0.id, $0) })
        var prog = board.teamProgress[teamID] ?? AutoChessTeamMapProgress(teamIndex: teamID, currentNodeID: board.nodes.first?.id ?? 0)
        var path: [Int] = [prog.currentNodeID]
        var remaining = max(0, steps)
        var forced = firstForcedHop
        var actualStepsMoved = 0

        while remaining > 0 {
            guard let cur = nodeByID[prog.currentNodeID], !cur.nextIDs.isEmpty else { break }
            let nextID: Int
            if let f = forced, cur.nextIDs.contains(f) {
                nextID = f
                forced = nil
            } else {
                // Prefer forward neighbors (not immediately bouncing back to previousNodeID) on the undirected random map.
                let forward = cur.nextIDs.filter { $0 != prog.previousNodeID }
                let pool = forward.isEmpty ? cur.nextIDs : forward
                // Sort unvisited first, then top-to-bottom by y so numbered choices ① ② ③ read cleanly!
                let ordered = pool.sorted { lhs, rhs in
                    let lu = !prog.visitedNodeIDs.contains(lhs)
                    let ru = !prog.visitedNodeIDs.contains(rhs)
                    if lu != ru { return lu }
                    let ly = nodeByID[lhs]?.y ?? 0
                    let ry = nodeByID[rhs]?.y ?? 0
                    return ly == ry ? lhs < rhs : ly < ry
                }
                let choicesIDs = Array(ordered.prefix(3))
                if allowForkPause && choicesIDs.count >= 2 {
                    // Pause right at the junction so the team picks a road in 2 seconds!
                    let sortedForDisplay = choicesIDs.sorted { (nodeByID[$0]?.y ?? 0) < (nodeByID[$1]?.y ?? 0) }
                    prog.pendingBranchChoices = sortedForDisplay
                    prog.remainingStepsAfterFork = remaining
                    board.teamProgress[teamID] = prog
                    let choices = sortedForDisplay.compactMap { nodeByID[$0] }
                    let tName = state.config.mode.isTeamMode ? Self.teamLabel(teamID) : "全班"
                    board.lastRollSummary = "\(tName) 掷出 \(face.badge)，抵达岔路口！请选择前进方向（剩余 \(remaining) 步）"
                    state.mapBoard = board
                    state.updatedAt = now
                    return AutoChessDiceRollResult(
                        teamIndex: teamID,
                        face: face,
                        effectiveSteps: steps,
                        pathNodeIDs: path,
                        landedNode: cur,
                        awaitingBranchChoices: choices,
                        allTeamsAtGate: false,
                        rollsInCycle: board.rollsInCurrentCycle,
                        rollsToTriggerBattle: board.rollsToTriggerBattle,
                        battleTriggered: false,
                        remainingActionPoints: prog.actionPoints
                    )
                } else {
                    nextID = choicesIDs[0]
                }
            }

            prog.previousNodeID = prog.currentNodeID
            prog.currentNodeID = nextID
            path.append(nextID)
            remaining -= 1
            actualStepsMoved += 1
        }

        // Credit distance steps using WYSIWYG actual steps (or die value when stuck at dead end).
        let distanceCredit = max(actualStepsMoved, face.milestoneSteps)
        prog.totalSteps += distanceCredit

        let landed = nodeByID[prog.currentNodeID] ?? board.nodes[0]
        let isFreshVisit = !prog.visitedNodeIDs.contains(landed.id)
        if isFreshVisit { prog.visitedNodeIDs.append(landed.id) }

        let precisionDouble = prog.pendingPrecisionDouble
        let arrivalSkill = prog.pendingSkillOnArrival
        prog.pendingPrecisionDouble = false
        prog.pendingSkillOnArrival = nil

        var highlights: [String] = []
        var rewardBadges: [AutoChessMapRewardBadge] = []
        var wasDoubled = false
        let tName = state.config.mode.isTeamMode ? Self.teamLabel(teamID) : "全班"
        let teamHeroes = state.heroes.filter { !state.config.mode.isTeamMode || $0.teamIndex == teamID }

        // 1. Resolve Wonder / Outpost / Sanctum node reward on fresh landing (precision-1 rolls trigger 2× wonder loot!)
        if isFreshVisit && landed.kind != .camp {
            let loops = (precisionDouble && landed.kind.isWonder) ? 2 : 1
            if loops == 2 {
                wasDoubled = true
                highlights.append("🔍 精搜双倍！\(tName)在「\(landed.title)」收获 2 份奇遇！")
                rewardBadges.append(AutoChessMapRewardBadge(symbol: "sparkles", label: "×2", tintHex: 0xFFD95A))
            }
            for loopIdx in 0..<loops {
                if let reward = applyWonderReward(kind: landed.kind, teamID: teamID, teamHeroes: teamHeroes, progress: &prog, catalog: catalog, now: now) {
                    highlights.append(reward.summary)
                    if loopIdx == 0 {
                        rewardBadges.append(contentsOf: reward.badges)
                    }
                }
            }
        }

        // 2. Distance Milestone reward every 4 cumulative steps!
        var milestoneClaimed = false
        while prog.totalSteps >= prog.nextMilestoneSteps {
            milestoneClaimed = true
            prog.milestonesClaimed += 1
            prog.nextMilestoneSteps += 4
            for h in teamHeroes {
                _ = grantScore(to: h.id, amount: 3)
            }
            if let lucky = teamHeroes.isEmpty ? nil : teamHeroes[nextInt(teamHeroes.count)] {
                let sp = draftMinionSpecies(for: lucky.id)
                _ = grantMinion(to: lucky.id, species: sp, star: 2, replaceWeakerIfHigher: true)
                highlights.append("🏅 远征里程碑 #\(prog.milestonesClaimed)！\(tName)全员 +3⭐积分，\(lucky.name) 空降 2★ 精英跟班！")
            } else {
                highlights.append("🏅 远征里程碑 #\(prog.milestonesClaimed)！\(tName)全员 +3⭐积分！")
            }
            rewardBadges.append(AutoChessMapRewardBadge(symbol: "rosette", label: "里程碑+3", tintHex: 0xFFD95A))
        }

        func shortSkillLabel(_ skill: AutoChessDiceSkillKind) -> String {
            switch skill {
            case .rushHorn: return "冲锋"
            case .doubleHarvest: return "双倍"
            case .aegisBlessing: return "圣盾"
            case .frostSnare: return "霜冻"
            case .ambushDrop: return "伏击"
            case .synergySiphon: return "窃取"
            }
        }

        // 3. Queue Quiz-Gated Map Skill from Special Dice Face, Waystone, OR Sanctum Boss Landmark!
        var triggeredSkill: AutoChessPendingMapSkill? = nil
        if let skill = arrivalSkill {
            triggeredSkill = AutoChessPendingMapSkill(
                id: nextDeterministicUUID(),
                teamIndex: teamID,
                skill: skill,
                sourceTitle: "\(tName) 掷出 \(face.badge)"
            )
            board.pendingSkill = triggeredSkill
            highlights.append("⚡ 触发特技【\(skill.title)】：答对 1 题立即发动（\(skill.effectSummary)）！")
            rewardBadges.append(AutoChessMapRewardBadge(symbol: "bolt.circle.fill", label: shortSkillLabel(skill), tintHex: 0xC99BFF))
        } else if isFreshVisit && (landed.kind == .waystone || landed.kind == .showdownGate || landed.kind == .finalBoss) {
            let pool = state.config.mode.isTeamMode
                ? (AutoChessDiceSkillKind.selfBuffs + AutoChessDiceSkillKind.disruptions)
                : AutoChessDiceSkillKind.selfBuffs
            let picked = pool[nextInt(pool.count)]
            triggeredSkill = AutoChessPendingMapSkill(
                id: nextDeterministicUUID(),
                teamIndex: teamID,
                skill: picked,
                sourceTitle: "\(tName) 探索「\(landed.title)」"
            )
            board.pendingSkill = triggeredSkill
            highlights.append("🗿 地标共鸣【\(picked.title)】：答对 1 题立即发动！")
            rewardBadges.append(AutoChessMapRewardBadge(symbol: "bolt.circle.fill", label: shortSkillLabel(picked), tintHex: 0xC99BFF))
        }

        board.teamProgress[teamID] = prog

        // Suggest next team with remaining AP as the default highlight, while any team with AP can freely roll!
        let teams = activeTeamIndices
        if let curIdx = teams.firstIndex(of: teamID) {
            for offset in 1...teams.count {
                let cand = teams[(curIdx + offset) % teams.count]
                if (board.teamProgress[cand]?.actionPoints ?? 0) > 0 {
                    board.activeTurnTeamIndex = cand
                    break
                }
            }
        }

        let battleTriggered = board.readyForBattle && board.pendingSkill == nil
        if board.readyForBattle {
            highlights.append("⚔️ 本轮合计已掷满 \(board.rollsInCurrentCycle)/\(board.rollsToTriggerBattle) 骰，全体即将进入第 \(state.currentStage) 关战斗！")
        }

        board.lastRollSummary = highlights.first ?? "\(tName) 掷出 \(face.badge)，抵达「\(landed.title)」"
        state.mapBoard = board
        state.updatedAt = now
        return AutoChessDiceRollResult(
            teamIndex: teamID,
            face: face,
            effectiveSteps: steps,
            pathNodeIDs: path,
            landedNode: landed,
            awaitingBranchChoices: [],
            wonderHighlights: highlights,
            rewardBadges: rewardBadges,
            precisionDoubled: wasDoubled,
            milestoneClaimed: milestoneClaimed,
            pioneerBonusAwarded: false,
            triggeredSkill: triggeredSkill,
            allTeamsAtGate: board.readyForBattle,
            rollsInCycle: board.rollsInCurrentCycle,
            rollsToTriggerBattle: board.rollsToTriggerBattle,
            battleTriggered: battleTriggered,
            remainingActionPoints: prog.actionPoints
        )
    }

    private mutating func applyWonderReward(
        kind: AutoChessMapNodeKind,
        teamID: Int,
        teamHeroes: [AutoChessHero],
        progress: inout AutoChessTeamMapProgress,
        catalog: GameCatalog,
        now: Date
    ) -> (summary: String, badges: [AutoChessMapRewardBadge])? {
        guard !teamHeroes.isEmpty else { return nil }
        let tName = state.config.mode.isTeamMode ? Self.teamLabel(teamID) : "全班"
        switch kind {
        case .treasure:
            for h in teamHeroes {
                _ = grantScore(to: h.id, amount: 2)
            }
            let gearPool = ["greatSword", "runeArmor", "actionRing", "galeLongbow", "oakHammer", "starlightBlade"]
                .filter { (try? catalog.item($0)) != nil }
            if let lucky = teamHeroes.indices.isEmpty ? nil : teamHeroes[nextInt(teamHeroes.count)],
               !gearPool.isEmpty {
                let picked = gearPool[nextInt(gearPool.count)]
                let gName = (try? catalog.item(picked).name) ?? picked
                _ = try? equipOrForge(studentID: lucky.id, itemID: picked, catalog: catalog)
                return (
                    "🎁 秘宝藏箱：\(tName)全员 +2⭐积分，\(lucky.name) 获「\(gName)」！",
                    [
                        AutoChessMapRewardBadge(symbol: "star.fill", label: "+2", tintHex: 0xFFD95A),
                        AutoChessMapRewardBadge(symbol: "shield.lefthalf.filled", label: gName, tintHex: 0x74C0FF)
                    ]
                )
            }
            return (
                "🎁 秘宝藏箱：\(tName)全员 +2⭐积分！",
                [AutoChessMapRewardBadge(symbol: "star.fill", label: "+2", tintHex: 0xFFD95A)]
            )

        case .forge:
            for h in teamHeroes {
                if let idx = state.heroes.firstIndex(where: { $0.id == h.id }) {
                    state.heroes[idx].forgeLevels[.weapon, default: 0] += 1
                }
            }
            progress.pendingFreeGadget = true
            return (
                "⚒️ 奇巧工坊：\(tName)全员武器锻造 +1，下战奇趣盲盒提前空降！",
                [AutoChessMapRewardBadge(symbol: "hammer.fill", label: "+1", tintHex: 0xFFA94D)]
            )

        case .caravan:
            for h in teamHeroes {
                let sp = draftMinionSpecies(for: h.id)
                _ = grantMinion(to: h.id, species: sp, star: 1)
            }
            return (
                "🚐 神秘商队：\(tName)全员按智能引力空降 1 只新跟班！",
                [AutoChessMapRewardBadge(symbol: "pawprint.fill", label: "+1", tintHex: 0x5CE1A6)]
            )

        case .shrine:
            for h in teamHeroes {
                if let idx = state.heroes.firstIndex(where: { $0.id == h.id }) {
                    state.heroes[idx].batteries = min(3, state.heroes[idx].batteries + 1)
                }
            }
            let effectiveTeam = state.config.mode.isTeamMode ? teamID : 0
            state.teamSynergyCharges[effectiveTeam, default: 0] += 3
            _ = checkAndRecordSynergyUpgrades(teamIndex: effectiveTeam)
            return (
                "⛩️ 祈愿神龛：\(tName)全员 +1⚡破盾充能，虚拟羁绊 +1 单位！",
                [
                    AutoChessMapRewardBadge(symbol: "bolt.fill", label: "+1", tintHex: 0x5EE6FF),
                    AutoChessMapRewardBadge(symbol: "sparkles", label: "羁绊+1", tintHex: 0xC99BFF)
                ]
            )

        case .pavilion:
            let effectiveTeam = state.config.mode.isTeamMode ? teamID : 0
            let pool: [AutoChessTeamBlessing] = [.silverAttackSpeed, .silverShield, .goldLightningChain, .goldAnswerSlime, .goldCritSplash]
            let unused = pool.filter { !state.teamBlessings[effectiveTeam, default: []].contains($0) }
            if let picked = unused.isEmpty ? nil : unused[nextInt(unused.count)] {
                let shortName: String = {
                    switch picked {
                    case .silverAttackSpeed: return "攻速"
                    case .silverShield: return "圣盾"
                    case .goldLightningChain: return "闪电"
                    case .goldAnswerSlime: return "史莱姆"
                    case .goldCritSplash: return "暴击"
                    case .prismaticDoubleUlt: return "双发"
                    case .prismaticAwakenNextBattle: return "觉醒"
                    }
                }()
                state.teamBlessings[effectiveTeam, default: []].append(picked)
                return (
                    "🔭 观星奇亭：\(tName)抽中【\(picked.title)】！",
                    [AutoChessMapRewardBadge(symbol: "sparkles", label: shortName, tintHex: 0xFFD95A)]
                )
            }
            for h in teamHeroes { _ = grantScore(to: h.id, amount: 3) }
            return (
                "🔭 观星奇亭：星辉普照，\(tName)全员 +3⭐积分！",
                [AutoChessMapRewardBadge(symbol: "star.fill", label: "+3", tintHex: 0xFFD95A)]
            )

        case .battleGate:
            progress.pendingOpeningMorale = true
            for h in teamHeroes {
                _ = grantScore(to: h.id, amount: 1)
                if let idx = state.heroes.firstIndex(where: { $0.id == h.id }) {
                    state.heroes[idx].batteries = min(3, state.heroes[idx].batteries + 1)
                }
            }
            return (
                "⚔️ 战备前哨：\(tName)整军充能！全员 +1⭐、+1⚡，下战开局全军狂暴 5 秒！",
                [
                    AutoChessMapRewardBadge(symbol: "star.fill", label: "+1", tintHex: 0xFFD95A),
                    AutoChessMapRewardBadge(symbol: "bolt.fill", label: "+1", tintHex: 0x5EE6FF),
                    AutoChessMapRewardBadge(symbol: "flame.fill", label: "狂暴", tintHex: 0xFF7B47)
                ]
            )

        case .showdownGate, .finalBoss:
            for h in teamHeroes {
                _ = grantScore(to: h.id, amount: 2)
            }
            if let lucky = teamHeroes.isEmpty ? nil : teamHeroes[nextInt(teamHeroes.count)] {
                let sp = draftMinionSpecies(for: lucky.id)
                _ = grantMinion(to: lucky.id, species: sp, star: 2, replaceWeakerIfHigher: true)
                return (
                    "👑 首领圣殿：\(tName)全员 +2⭐积分，\(lucky.name) 空降 2★ 精英跟班！",
                    [
                        AutoChessMapRewardBadge(symbol: "star.fill", label: "+2", tintHex: 0xFFD95A),
                        AutoChessMapRewardBadge(symbol: "pawprint.fill", label: "2★", tintHex: 0x5EE6FF)
                    ]
                )
            }
            return (
                "👑 首领圣殿：\(tName)全员 +2⭐积分！",
                [AutoChessMapRewardBadge(symbol: "star.fill", label: "+2", tintHex: 0xFFD95A)]
            )

        case .waystone:
            return nil // Handled via quiz-gated skill queue right after landing

        default:
            return nil
        }
    }

    /// Resolves the pending quiz-gated map skill (called after the teacher grades 1 question in `QuizDock`).
    @discardableResult
    public mutating func resolveMapSkillQuiz(
        passed: Bool,
        correctStudentIDs: [String],
        stars: Int,
        catalog: GameCatalog,
        firstCorrectID: String? = nil,
        prompt: String? = nil,
        now: Date = Date()
    ) -> String {
        for sid in correctStudentIDs {
            _ = recordAnswer(studentID: sid, kind: .quiz(stars: stars), catalog: catalog, now: now)
        }
        if let first = firstCorrectID, correctStudentIDs.contains(first) {
            _ = awardFirstCorrectBonus(studentID: first, prompt: prompt, now: now)
        }
        guard var board = state.mapBoard, let pending = board.pendingSkill else {
            return "答题完成！"
        }
        board.pendingSkill = nil
        let teamID = pending.teamIndex
        let tName = state.config.mode.isTeamMode ? Self.teamLabel(teamID) : "全班"
        let teamHeroes = state.heroes.filter { !state.config.mode.isTeamMode || $0.teamIndex == teamID }

        if !passed {
            // Gentle encouragement: no harsh punishment, give +1⚡ to first team hero so momentum stays positive.
            if let first = teamHeroes.first, let idx = state.heroes.firstIndex(where: { $0.id == first.id }) {
                state.heroes[idx].batteries = min(3, state.heroes[idx].batteries + 1)
            }
            let msg = "💫 【\(pending.skill.title)】本次未发动，赠送 1⚡ 鼓励充能！"
            board.lastRollSummary = msg
            state.mapBoard = board
            state.updatedAt = now
            return msg
        }

        // Pick leading rival team for disruption skills.
        let rivalTeam: Int? = activeTeamIndices
            .filter { $0 != teamID }
            .max { lhs, rhs in
                let ls = board.teamProgress[lhs]?.totalSteps ?? 0
                let rs = board.teamProgress[rhs]?.totalSteps ?? 0
                if ls != rs { return ls < rs }
                return teamScore(for: lhs) < teamScore(for: rhs)
            }

        let summary: String
        switch pending.skill {
        case .rushHorn:
            if var p = board.teamProgress[teamID] {
                p.totalSteps += 2
                p.pendingOpeningMorale = true
                while p.totalSteps >= p.nextMilestoneSteps {
                    p.milestonesClaimed += 1
                    p.nextMilestoneSteps += 4
                    for h in teamHeroes { _ = grantScore(to: h.id, amount: 3) }
                }
                board.teamProgress[teamID] = p
            }
            summary = "🌟 \(tName)发动【顺风冲锋号】！额外 +2 里程步，下战开局全军狂暴 5 秒！"

        case .doubleHarvest:
            for h in teamHeroes {
                if let idx = state.heroes.firstIndex(where: { $0.id == h.id }) {
                    state.heroes[idx].batteries = min(3, state.heroes[idx].batteries + 1)
                }
            }
            for i in 0..<min(2, max(1, teamHeroes.count)) {
                let target = teamHeroes[i % teamHeroes.count]
                let sp = draftMinionSpecies(for: target.id)
                _ = grantMinion(to: target.id, species: sp, star: 1)
            }
            summary = "🔮 \(tName)发动【秘境双倍收获】！全员 +1⚡充能并空降跟班增援！"

        case .aegisBlessing:
            for h in teamHeroes {
                if let idx = state.heroes.firstIndex(where: { $0.id == h.id }) {
                    state.heroes[idx].forgeLevels[.weapon, default: 0] += 1
                }
            }
            let eff = state.config.mode.isTeamMode ? teamID : 0
            if !state.teamBlessings[eff, default: []].contains(.silverShield) {
                state.teamBlessings[eff, default: []].append(.silverShield)
            }
            summary = "🛡️ \(tName)发动【圣光护体阵】！全员武器锻造 +1 并点亮银色圣盾祝福！"

        case .frostSnare:
            if let rival = rivalTeam, var rp = board.teamProgress[rival] {
                rp.pendingDiceSlow = true
                rp.pendingOpeningFreeze = true
                board.teamProgress[rival] = rp
                summary = "🧊 \(tName)发动【霜冻路障】！\(Self.teamLabel(rival))下次骰点 -1 且下战开局冰冻 5.5 秒！"
            } else {
                summary = "🧊 \(tName)触发霜冻结界，全员 +2⭐积分！"
                for h in teamHeroes { _ = grantScore(to: h.id, amount: 2) }
            }

        case .ambushDrop:
            if let rival = rivalTeam, var rp = board.teamProgress[rival] {
                rp.pendingOpeningBonusMob = true
                board.teamProgress[rival] = rp
                summary = "🌀 \(tName)发动【怪潮伏击】！下战开局直接向\(Self.teamLabel(rival))空降捣蛋怪群！"
            } else {
                summary = "🌀 \(tName)触发伏击奇袭，全员 +2⭐积分！"
                for h in teamHeroes { _ = grantScore(to: h.id, amount: 2) }
            }

        case .synergySiphon:
            let eff = state.config.mode.isTeamMode ? teamID : 0
            if let rival = rivalTeam {
                let taken = min(2, state.teamSynergyCharges[rival, default: 0])
                state.teamSynergyCharges[rival, default: 0] -= taken
                state.teamSynergyCharges[eff, default: 0] += max(2, taken)
                _ = checkAndRecordSynergyUpgrades(teamIndex: eff)
                for h in teamHeroes { _ = grantScore(to: h.id, amount: 1) }
                summary = "🧲 \(tName)发动【奇趣顺手牵羊】！吸取\(Self.teamLabel(rival))羁绊充能，己方全员 +1⭐积分！"
            } else {
                state.teamSynergyCharges[eff, default: 0] += 3
                _ = checkAndRecordSynergyUpgrades(teamIndex: eff)
                summary = "🧲 \(tName)触发羁绊虹吸，虚拟羁绊 +1 单位！"
            }
        }

        board.lastRollSummary = summary
        state.mapBoard = board
        state.updatedAt = now
        return summary
    }

    /// Skips the current pending quiz-gated map skill without penalty.
    public mutating func dismissPendingMapSkill(now: Date = Date()) {
        state.mapBoard?.pendingSkill = nil
        state.updatedAt = now
    }
}

private extension AutoChessConfig {
    var configDifficultyHealthPercent: Int { difficulty.healthPercent }
}
