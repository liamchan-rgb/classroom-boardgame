import Foundation
import ClassroomGameCore

/// Countdown preset options for the Endless Trial Tower.
public enum TrialTowerDuration: Int, CaseIterable, Codable, Equatable {
    case five = 5
    case eight = 8
    case ten = 10

    public var seconds: Int { rawValue * 60 }
    public var title: String { "\(rawValue) 分钟" }
}

/// Pure-equipment drop earned during a Trial Tower run.
public struct TrialTowerDrop: Equatable, Codable, Identifiable {
    public var itemID: String
    public var sourceFloor: Int
    public var rarity: ItemRarity
    public var id: String { "\(sourceFloor):\(itemID)" }
    public init(itemID: String, sourceFloor: Int, rarity: ItemRarity) {
        self.itemID = itemID
        self.sourceFloor = sourceFloor
        self.rarity = rarity
    }
}

/// Enemy instance on a Trial Tower floor (scaled from catalog + tower difficulty + participant count + floor curve).
public struct TrialTowerMonster: Equatable, Identifiable {
    public var id: String
    public var templateID: String
    public var name: String
    public var boss: Bool
    public var maxHP: Int
    public var hp: Int
    public var maxShield: Int
    public var shield: Int
    public var damageBonus: Int
    public var damageBuff: Int = 0
    public var damageBuffRounds: Int = 0
    public var attack: AttackDefinition
    public var skills: [String]
    public var isAlive: Bool { hp > 0 }
}

/// Hero snapshot entering the Endless Trial Tower, carrying genuine equipment, class skills, sets, and attributes.
public struct TrialTowerHero: Equatable, Identifiable {
    public static let supportClasses: Set<String> = ["acolyte", "guardian", "bard", "paladin", "druid"]

    public var id: String
    public var name: String
    public var isHost: Bool
    public var classID: String
    public var className: String
    public var isSupportClass: Bool
    public var maxHP: Int
    public var hp: Int
    public var shield: Int
    public var baseAP: Int
    public var baseDamageBonus: Int
    public var damageBuff: Int = 0
    public var damageBuffRounds: Int = 0
    public var weaponAttack: AttackDefinition
    public var weaponID: String?
    public var armorID: String?
    public var accessoryID: String?
    public var completeSetID: String?
    public var completeSetSkillID: String?
    public var classSkills: [String]
    public var totalDamageDealt: Int = 0
    public var rightAnswers: Int = 0
    public var revengeCrits: Int = 0
    public var drops: [TrialTowerDrop] = []
    public var lootedItemIDs: Set<String> { Set(drops.map(\.itemID)) }
    public var isAlive: Bool { hp > 0 }

    public var totalDamageModifier: Int { baseDamageBonus + (damageBuffRounds > 0 ? damageBuff : 0) }
}

/// Recorded combat action from the latest Trial Tower round, used for stage VFX, floating numbers, and dice display.
public struct TrialTowerActionEvent: Equatable, Identifiable {
    public enum Kind: Equatable {
        case weaponAttack, extraStrike, skillCast, revive, teamRally, enemyAttack, enemySkill, fullWipeRetreat
    }
    public var id: String
    public var actorID: String
    public var targetIDs: [String]
    public var kind: Kind
    public var skillID: String?
    public var label: String
    public var dieSides: Int
    public var rolledValues: [Int]
    public var naturalTwenty: Bool
    public var damage: Int
    public var heal: Int
    public var shield: Int
    public var isRevengeCrit: Bool
    public var isTeamCombo: Bool
}

public struct TrialTowerMVP: Equatable {
    public var topDamageHeroID: String?
    public var topDamageAmount: Int
    public var topCorrectHeroID: String?
    public var topCorrectCount: Int
    public var topRevengeHeroID: String?
    public var topRevengeCount: Int
}

/// Pure-equipment milestone drop table (strictly `.equipment`, per-student independent & deduplicated).
public enum TrialLootTable {
    public static func isMilestoneFloor(_ floor: Int) -> Bool {
        floor == 1 || floor == 3 || floor == 5 || floor == 7 || (floor >= 9 && floor % 2 == 1)
    }

    public static func equipmentPools(catalog: GameCatalog) -> EquipmentPools {
        var common: [ItemDefinition] = []
        var rare: [ItemDefinition] = []
        var rareSet: [ItemDefinition] = []
        var epic: [ItemDefinition] = []
        var epicSet: [ItemDefinition] = []
        var legendary: [ItemDefinition] = []
        var legendarySet: [ItemDefinition] = []
        var legendaryWeaponsAndSet: [ItemDefinition] = []

        for item in catalog.items where item.kind == .equipment {
            let rarity = ItemRarity.of(item.id, item: item)
            let isSet = item.setID != nil
            switch rarity {
            case .common:
                common.append(item)
            case .rare:
                rare.append(item)
                if isSet { rareSet.append(item) }
            case .epic:
                epic.append(item)
                if isSet { epicSet.append(item) }
            case .legendary:
                legendary.append(item)
                if isSet { legendarySet.append(item) }
                if isSet || item.slot == .weapon { legendaryWeaponsAndSet.append(item) }
            }
        }
        return EquipmentPools(
            common: common,
            rare: rare,
            rareSet: rareSet.isEmpty ? rare : rareSet,
            epic: epic,
            epicSet: epicSet.isEmpty ? epic : epicSet,
            legendary: legendary,
            legendarySet: legendarySet.isEmpty ? legendary : legendarySet,
            legendaryWeaponsAndSet: legendaryWeaponsAndSet.isEmpty ? legendary : legendaryWeaponsAndSet
        )
    }

    public struct EquipmentPools {
        public let common: [ItemDefinition]
        public let rare: [ItemDefinition]
        public let rareSet: [ItemDefinition]
        public let epic: [ItemDefinition]
        public let epicSet: [ItemDefinition]
        public let legendary: [ItemDefinition]
        public let legendarySet: [ItemDefinition]
        public let legendaryWeaponsAndSet: [ItemDefinition]
    }

    public static func rollMilestoneDrop(
        for hero: TrialTowerHero,
        floor: Int,
        difficulty: GameDifficulty,
        catalog: GameCatalog,
        dice: inout MiniGameDice
    ) -> TrialTowerDrop? {
        guard isMilestoneFloor(floor) else { return nil }
        let pools = equipmentPools(catalog: catalog)
        let r = dice.roll(100)
        var candidates: [ItemDefinition]
        var preferredPool = false

        switch floor {
        case 1:
            switch difficulty {
            case .easy, .normal:
                candidates = r <= 70 ? pools.common : pools.rare
            case .hard:
                candidates = r <= 40 ? pools.common : pools.rare
            case .nightmare:
                candidates = pools.rare
            }
        case 3:
            switch difficulty {
            case .easy, .normal:
                candidates = r <= 80 ? pools.rare : pools.rareSet
            case .hard:
                candidates = r <= 55 ? pools.rare : pools.epic
            case .nightmare:
                candidates = r <= 80 ? pools.epic : pools.epicSet
            }
        case 5:
            switch difficulty {
            case .easy, .normal:
                candidates = r <= 75 ? pools.epic : pools.epicSet
            case .hard:
                candidates = r <= 50 ? pools.epic : (r <= 85 ? pools.epicSet : pools.legendary)
            case .nightmare:
                candidates = r <= 60 ? pools.legendary : pools.legendarySet
            }
        case 7:
            switch difficulty {
            case .easy, .normal:
                candidates = r <= 65 ? pools.epic : pools.legendary
            case .hard:
                candidates = r <= 40 ? pools.epic : pools.legendary
            case .nightmare:
                candidates = pools.legendaryWeaponsAndSet
            }
        default: // Odd floors 9, 11, 13...
            preferredPool = difficulty == .nightmare
            switch difficulty {
            case .easy, .normal:
                candidates = pools.legendary
            case .hard:
                candidates = r <= 70 ? pools.legendarySet : pools.legendary
            case .nightmare:
                candidates = pools.legendarySet
            }
        }

        return pickUnique(
            from: candidates,
            existingDrops: hero.drops,
            prioritizeUncollectedSlot: preferredPool,
            fallbackPool: pools.legendary + pools.epic + pools.rare + pools.common,
            floor: floor,
            catalog: catalog,
            dice: &dice
        )
    }

    public static func rollParticipationDrop(
        for hero: TrialTowerHero,
        catalog: GameCatalog,
        dice: inout MiniGameDice
    ) -> TrialTowerDrop? {
        let pools = equipmentPools(catalog: catalog)
        return pickUnique(
            from: pools.common,
            existingDrops: hero.drops,
            prioritizeUncollectedSlot: false,
            fallbackPool: pools.rare + pools.common,
            floor: 0,
            catalog: catalog,
            dice: &dice
        )
    }

    private static func pickUnique(
        from primary: [ItemDefinition],
        existingDrops: [TrialTowerDrop],
        prioritizeUncollectedSlot: Bool,
        fallbackPool: [ItemDefinition],
        floor: Int,
        catalog: GameCatalog,
        dice: inout MiniGameDice
    ) -> TrialTowerDrop? {
        let owned = Set(existingDrops.map(\.itemID))
        var pool = primary.filter { !owned.contains($0.id) }
        if prioritizeUncollectedSlot && !pool.isEmpty {
            let ownedSlots = Set(existingDrops.compactMap { try? catalog.item($0.itemID).slot })
            let newSlotItems = pool.filter { item in item.slot.map { !ownedSlots.contains($0) } ?? false }
            if !newSlotItems.isEmpty { pool = newSlotItems }
        }
        if pool.isEmpty {
            pool = fallbackPool.filter { !owned.contains($0.id) }
        }
        guard !pool.isEmpty else { return nil }
        let chosen = dice.shuffle(pool.sorted { $0.id < $1.id })[0]
        return TrialTowerDrop(itemID: chosen.id, sourceFloor: floor, rarity: ItemRarity.of(chosen.id, item: chosen))
    }
}

/// Core Endless Trial Tower state machine: 10-minute rapid floor progression powered by authentic equipment,
/// class roles, 3-piece set ultimates, mistake revenge crits, class combos, and isolated consumable snapshots.
public struct TrialTower: Equatable {
    public let difficulty: GameDifficulty
    public var floor: Int = 1
    public var highestFloorReached: Int = 1
    public var bestClearedFloor: Int = 0
    public var round: Int = 0
    public var heroes: [TrialTowerHero]
    public var monsters: [TrialTowerMonster] = []
    /// Temporary deep-copied supplies (`heroID -> [itemID: count]`), isolated from the main campaign inventory.
    public var supplies: [String: [String: Int]]
    public var claimedMilestoneFloors: Set<Int> = []
    public var finished: Bool = false

    public var durationMinutes: Int
    public var remainingSeconds: Int
    public var paused: Bool = false

    public var lastEvents: [TrialTowerActionEvent] = []
    public var lastDropsByHero: [String: TrialTowerDrop] = [:]
    public var lastFloorCleared: Bool = false
    public var lastClearedFloor: Int? = nil
    /// Snapshot of the just-defeated floor's monsters (at 0 HP) before `spawnFloor(floor + 1)` replaced `monsters`,
    /// allowing the stage to play their full hit, HP-drain, and 40-frame death dissolution animations before transitioning.
    public var lastClearedMonsters: [TrialTowerMonster] = []
    public var lastFullWipeRetreated: Bool = false
    public var lastRetreatFromFloor: Int? = nil
    /// Snapshot of the floor's monsters right before a full-wipe retreat respawned `floor - 1`.
    public var lastRetreatMonsters: [TrialTowerMonster] = []
    public var lastTeamCombo: Bool = false
    public var lastCounterTriggered: Bool = false

    public init(
        state: GameState,
        catalog: GameCatalog,
        includeHost: Bool = false,
        durationMinutes: Int = 8,
        dice: inout MiniGameDice
    ) throws {
        self.difficulty = state.effectiveDifficulty
        let clampedMinutes = [5, 8, 10].contains(durationMinutes) ? durationMinutes : 8
        self.durationMinutes = clampedMinutes
        self.remainingSeconds = clampedMinutes * 60

        let rawPlayers = state.players.filter { !$0.host || includeHost }.sorted { $0.id < $1.id }
        let selectedPlayers = Array(rawPlayers.prefix(7))
        var builtHeroes: [TrialTowerHero] = []
        var initialSupplies: [String: [String: Int]] = [:]

        for unit in selectedPlayers {
            let stats = try GameRules.attributes(unit, catalog: catalog)
            let cls = try catalog.playerClass(unit.templateID)
            let weaponAttack = (try? GameRules.attack(unit, catalog: catalog)) ?? AttackDefinition(dice: DiceFormula(sides: 6, count: 1), range: 0)
            let completeSet = catalog.sets.first { setDef in setDef.items.allSatisfy(unit.equipment.itemIDs.contains) }
            builtHeroes.append(TrialTowerHero(
                id: unit.id,
                name: unit.shortName,
                isHost: unit.host,
                classID: unit.templateID,
                className: cls.name,
                isSupportClass: TrialTowerHero.supportClasses.contains(unit.templateID),
                maxHP: stats.maximumHealth,
                hp: stats.maximumHealth,
                shield: max(0, unit.shield),
                baseAP: stats.baseAP,
                baseDamageBonus: stats.damage,
                damageBuff: 0,
                damageBuffRounds: 0,
                weaponAttack: weaponAttack,
                weaponID: unit.equipment.weapon,
                armorID: unit.equipment.armor,
                accessoryID: unit.equipment.accessory,
                completeSetID: completeSet?.id,
                completeSetSkillID: completeSet?.skill,
                classSkills: cls.skills
            ))
            var pack: [String: Int] = [:]
            for (itemID, count) in unit.inventory where count > 0 {
                if let def = try? catalog.item(itemID), def.kind == .consumable || def.kind == .revivalStone {
                    pack[itemID] = count
                }
            }
            if !pack.isEmpty { initialSupplies[unit.id] = pack }
        }
        self.heroes = builtHeroes
        self.supplies = initialSupplies
        try spawnFloor(1, catalog: catalog, dice: &dice)
    }

    public var participantCount: Int { PartyScaling.clampedParticipants(max(1, heroes.count)) }

    /// Monster HP scaling percentage relative to catalog base HP on the current floor.
    public var currentMonsterHPPercent: Int {
        (difficulty.towerHealthPercent * PartyScaling.hpPercent(participants: participantCount) * PartyScaling.towerFloorHPPercent(floor: floor) + 5_000) / 10_000
    }

    /// Monster flat damage bonus on the current floor (for single boss / first enemy display).
    public var currentMonsterDamageBonus: Int {
        let enemyCount = max(1, monsters.filter(\.isAlive).count)
        return difficulty.towerDamageBonus
            + PartyScaling.damageBonus(participants: participantCount, enemyCount: enemyCount)
            + PartyScaling.towerFloorDamageBonus(floor: floor)
    }

    /// Reconfigures timer duration while keeping elapsed progress sensible before timeout.
    public mutating func setDuration(minutes: Int) {
        let valid = [5, 8, 10].contains(minutes) ? minutes : 8
        let elapsed = max(0, durationMinutes * 60 - remainingSeconds)
        durationMinutes = valid
        remainingSeconds = max(1, valid * 60 - elapsed)
    }

    public static func encounterPool(for floor: Int) -> [[String]] {
        switch floor {
        case 1:
            return [["slime", "slime"], ["hopShroom", "acornBandit"], ["slime", "bubbleCrab"]]
        case 2:
            return [["wolf", "slime"], ["goblinArcher", "hopShroom"], ["stingWasp", "bubbleCrab"]]
        case 3:
            return [["wolf", "goblinShaman"], ["brambleSprite", "goblinArcher"], ["stingWasp", "stingWasp"]]
        case 4:
            return [["stoneGuardian", "goblinShaman"], ["emberLizard", "wolf"], ["shadowOwl", "brambleSprite"]]
        case 5:
            return [["mushroomKing"], ["caveTroll"], ["goblinWarlord"]]
        case 6:
            return [["runeKnight", "shadowOwl"], ["crystalGolem"], ["frostAlphaWolf", "wolf"]]
        case 7:
            return [["crystalGolem", "goblinShaman"], ["frostAlphaWolf", "runeKnight"], ["emberLizard", "crystalGolem"]]
        case 8:
            return [["thornTreant"], ["ruinDragon"]]
        case 9:
            return [["frostPhoenix"]]
        case 10:
            return [["eclipseBehemoth"]]
        default:
            let cycle = ["thornTreant", "ruinDragon", "frostPhoenix", "eclipseBehemoth"]
            return [[cycle[(floor - 11) % cycle.count]]]
        }
    }

    public mutating func spawnFloor(_ targetFloor: Int, catalog: GameCatalog, dice: inout MiniGameDice) throws {
        floor = max(1, targetFloor)
        highestFloorReached = max(highestFloorReached, floor)
        let pool = Self.encounterPool(for: floor)
        let templates = pool.count == 1 ? pool[0] : dice.shuffle(pool)[0]
        let enemyCount = templates.count
        var built: [TrialTowerMonster] = []
        for (i, templateID) in templates.enumerated() {
            let def = try catalog.monster(templateID)
            let attrs = difficulty.towerMonsterAttributes(def.attributes, floor: floor, participants: participantCount, enemyCount: enemyCount)
            let shield = difficulty.towerMonsterShield(def.shield, floor: floor, participants: participantCount)
            built.append(TrialTowerMonster(
                id: "t-f\(floor)-\(i + 1)",
                templateID: templateID,
                name: def.name,
                boss: def.boss || def.attributes.maximumHealth >= 36,
                maxHP: attrs.maximumHealth,
                hp: attrs.maximumHealth,
                maxShield: shield,
                shield: shield,
                damageBonus: attrs.damage,
                attack: def.attack,
                skills: def.skills
            ))
        }
        monsters = built
    }

    /// Uses a consumable or revival stone from `supplies` (isolated from main campaign bag).
    @discardableResult
    public mutating func useSupply(holderID: String, itemID: String, targetID: String, catalog: GameCatalog) throws -> TrialTowerActionEvent {
        guard !finished else { throw GameError("试炼已结算。") }
        let def = try catalog.item(itemID)
        guard def.kind == .consumable || def.kind == .revivalStone else { throw GameError("只能使用药水或复活石。") }
        guard let count = supplies[holderID]?[itemID], count > 0 else { throw GameError("背包没有该补给。") }
        guard let targetIdx = heroes.firstIndex(where: { $0.id == targetID }) else { throw GameError("找不到目标角色。") }

        var healed = 0
        var shielded = 0
        if def.kind == .revivalStone {
            guard !heroes[targetIdx].isAlive else { throw GameError("复活石只能用于倒地的队友。") }
            healed = (heroes[targetIdx].maxHP + 1) / 2
            heroes[targetIdx].hp = healed
            heroes[targetIdx].shield = 0
            heroes[targetIdx].damageBuff = 0
            heroes[targetIdx].damageBuffRounds = 0
        } else {
            guard heroes[targetIdx].isAlive else { throw GameError("目标已倒地，请先使用复活石。") }
            let needHeal = def.heal > 0 && heroes[targetIdx].hp < heroes[targetIdx].maxHP
            let needShield = def.shield > heroes[targetIdx].shield
            guard needHeal || needShield else { throw GameError("目标生命已满且已有更高护盾。") }
            if def.heal > 0 {
                let before = heroes[targetIdx].hp
                heroes[targetIdx].hp = min(heroes[targetIdx].maxHP, before + def.heal)
                healed = heroes[targetIdx].hp - before
            }
            if def.shield > heroes[targetIdx].shield {
                shielded = def.shield - heroes[targetIdx].shield
                heroes[targetIdx].shield = def.shield
            }
        }
        if count == 1 { supplies[holderID]?.removeValue(forKey: itemID) }
        else { supplies[holderID]?[itemID] = count - 1 }

        let ev = TrialTowerActionEvent(
            id: UUID().uuidString,
            actorID: holderID,
            targetIDs: [targetID],
            kind: def.kind == .revivalStone ? .revive : .skillCast,
            skillID: itemID,
            label: def.name,
            dieSides: 0,
            rolledValues: [],
            naturalTwenty: false,
            damage: 0,
            heal: healed,
            shield: shielded,
            isRevengeCrit: false,
            isTeamCombo: false
        )
        lastEvents = [ev]
        return ev
    }

    public mutating func resolve(
        _ q: MiniGameRound,
        revenges: Set<String> = [],
        catalog: GameCatalog,
        dice: inout MiniGameDice
    ) throws {
        guard !finished else { return }
        round += 1
        lastEvents = []
        lastDropsByHero = [:]
        lastFloorCleared = false
        lastClearedFloor = nil
        lastClearedMonsters = []
        lastFullWipeRetreated = false
        lastRetreatFromFloor = nil
        lastRetreatMonsters = []
        lastTeamCombo = false
        lastCounterTriggered = false

        // 1) Check Full-Class Combo ("全班齐心 +25% 伤害 & 全队 +3 护盾")
        let studentIDs = heroes.filter { !$0.isHost }.map(\.id)
        let teamCombo = !q.singleStudent
            && !q.answers.isEmpty
            && !studentIDs.isEmpty
            && studentIDs.allSatisfy { id in q.answers.contains { $0.player == id && $0.right } }
            && q.answers.allSatisfy(\.right)
        lastTeamCombo = teamCombo
        if teamCombo {
            var rallied: [String] = []
            for i in heroes.indices where heroes[i].isAlive {
                heroes[i].shield += 3
                rallied.append(heroes[i].id)
            }
            if !rallied.isEmpty {
                lastEvents.append(TrialTowerActionEvent(
                    id: UUID().uuidString, actorID: rallied[0], targetIDs: rallied, kind: .teamRally,
                    skillID: nil, label: "全班齐心", dieSides: 0, rolledValues: [], naturalTwenty: false,
                    damage: 0, heal: 0, shield: 3, isRevengeCrit: false, isTeamCombo: true
                ))
            }
        }

        // 2) Heroes Act
        for answer in q.answers where answer.right {
            guard let heroIndex = heroes.firstIndex(where: { $0.id == answer.player }) else { continue }
            heroes[heroIndex].rightAnswers += 1
            let isRevenge = revenges.contains(answer.player)
            if isRevenge { heroes[heroIndex].revengeCrits += 1 }

            let wasDown = !heroes[heroIndex].isAlive
            if wasDown {
                let reviveHP = (heroes[heroIndex].maxHP + 1) / 2
                heroes[heroIndex].hp = reviveHP
                heroes[heroIndex].shield = 0
                heroes[heroIndex].damageBuff = 0
                heroes[heroIndex].damageBuffRounds = 0
                lastEvents.append(TrialTowerActionEvent(
                    id: UUID().uuidString, actorID: heroes[heroIndex].id, targetIDs: [heroes[heroIndex].id],
                    kind: .revive, skillID: nil, label: "答对自救", dieSides: 0, rolledValues: [],
                    naturalTwenty: false, damage: 0, heal: reviveHP, shield: 0,
                    isRevengeCrit: isRevenge, isTeamCombo: teamCombo
                ))
                guard monsters.contains(where: \.isAlive) else { continue }
                performWeaponStrike(heroIndex: heroIndex, multiplierPercent: 100, isExtra: false, isRevenge: isRevenge, teamCombo: teamCombo, dice: &dice)
                continue
            }

            guard monsters.contains(where: \.isAlive) else { continue }

            switch q.level {
            case 1:
                performWeaponStrike(heroIndex: heroIndex, multiplierPercent: 100, isExtra: false, isRevenge: isRevenge, teamCombo: teamCombo, dice: &dice)
                if heroes[heroIndex].baseAP >= 4 && monsters.contains(where: \.isAlive) {
                    performWeaponStrike(heroIndex: heroIndex, multiplierPercent: 75, isExtra: true, isRevenge: isRevenge, teamCombo: teamCombo, dice: &dice)
                }
            case 2:
                if heroes[heroIndex].isSupportClass {
                    performWeaponStrike(heroIndex: heroIndex, multiplierPercent: 100, isExtra: false, isRevenge: isRevenge, teamCombo: teamCombo, dice: &dice)
                    let skillID = chooseSupportClassSkill(for: heroes[heroIndex], catalog: catalog)
                    try performSkill(heroIndex: heroIndex, skillID: skillID, multiplierPercent: 100, extraFlatDamage: 0, isRevenge: isRevenge, teamCombo: teamCombo, catalog: catalog, dice: &dice)
                } else {
                    let skillID = chooseOffensiveClassSkill(for: heroes[heroIndex], catalog: catalog)
                    try performSkill(heroIndex: heroIndex, skillID: skillID, multiplierPercent: 100, extraFlatDamage: 0, isRevenge: isRevenge, teamCombo: teamCombo, catalog: catalog, dice: &dice)
                }
            default: // ★★★
                if let setSkillID = heroes[heroIndex].completeSetSkillID {
                    let weaponFlat = max(0, heroes[heroIndex].weaponAttack.dice.flat)
                    let skillDef = try catalog.skill(setSkillID)
                    let hasDamage = skillDef.effects.contains { $0.kind == .damage }
                    try performSkill(heroIndex: heroIndex, skillID: setSkillID, multiplierPercent: 100, extraFlatDamage: weaponFlat, isRevenge: isRevenge, teamCombo: teamCombo, catalog: catalog, dice: &dice)
                    if !hasDamage && monsters.contains(where: \.isAlive) {
                        performWeaponStrike(heroIndex: heroIndex, multiplierPercent: 100, isExtra: false, isRevenge: isRevenge, teamCombo: teamCombo, dice: &dice)
                    }
                } else {
                    let skillID = chooseUltimateClassSkill(for: heroes[heroIndex], catalog: catalog)
                    let skillDef = try catalog.skill(skillID)
                    let hasDamage = skillDef.effects.contains { $0.kind == .damage }
                    try performSkill(heroIndex: heroIndex, skillID: skillID, multiplierPercent: 130, extraFlatDamage: 0, isRevenge: isRevenge, teamCombo: teamCombo, catalog: catalog, dice: &dice)
                    if !hasDamage && monsters.contains(where: \.isAlive) {
                        performWeaponStrike(heroIndex: heroIndex, multiplierPercent: 130, isExtra: false, isRevenge: isRevenge, teamCombo: teamCombo, dice: &dice)
                    }
                }
            }
        }

        // 3) Check Floor Clear -> Immediate Milestone Loot + Next Floor (NO counterattack)
        if monsters.allSatisfy({ !$0.isAlive }) {
            lastFloorCleared = true
            lastClearedFloor = floor
            lastClearedMonsters = monsters
            bestClearedFloor = max(bestClearedFloor, floor)
            if TrialLootTable.isMilestoneFloor(floor) && !claimedMilestoneFloors.contains(floor) {
                claimedMilestoneFloors.insert(floor)
                for i in heroes.indices where !heroes[i].isHost {
                    if let drop = TrialLootTable.rollMilestoneDrop(for: heroes[i], floor: floor, difficulty: difficulty, catalog: catalog, dice: &dice) {
                        heroes[i].drops.append(drop)
                        lastDropsByHero[heroes[i].id] = drop
                    }
                }
            }
            try spawnFloor(floor + 1, catalog: catalog, dice: &dice)
            tickBuffs()
            return
        }

        // 4) Counterattack Check
        let shouldCounter: Bool = q.singleStudent ? (q.answers.first?.right == false) : (q.answers.isEmpty || q.rightCount * 2 < heroes.count)
        if shouldCounter {
            lastCounterTriggered = true
            for mIndex in monsters.indices where monsters[mIndex].isAlive {
                guard heroes.contains(where: \.isAlive) else { break }
                try performMonsterAction(monsterIndex: mIndex, catalog: catalog, dice: &dice)
            }
            if heroes.allSatisfy({ !$0.isAlive }) {
                lastFullWipeRetreated = true
                lastRetreatFromFloor = floor
                lastRetreatMonsters = monsters
                for i in heroes.indices {
                    heroes[i].hp = (heroes[i].maxHP + 1) / 2
                    heroes[i].shield = 0
                    heroes[i].damageBuff = 0
                    heroes[i].damageBuffRounds = 0
                }
                let retreatFloor = max(1, floor - 1)
                lastEvents.append(TrialTowerActionEvent(
                    id: UUID().uuidString, actorID: "party", targetIDs: heroes.map(\.id), kind: .fullWipeRetreat,
                    skillID: nil, label: "全队重整 · 退回第 \(retreatFloor) 层", dieSides: 0, rolledValues: [],
                    naturalTwenty: false, damage: 0, heal: 0, shield: 0, isRevengeCrit: false, isTeamCombo: false
                ))
                try spawnFloor(retreatFloor, catalog: catalog, dice: &dice)
            }
        }
        tickBuffs()
    }

    public mutating func finishTower(catalog: GameCatalog, dice: inout MiniGameDice) {
        guard !finished else { return }
        finished = true
        paused = true
        if bestClearedFloor < 1 {
            for i in heroes.indices where !heroes[i].isHost && heroes[i].rightAnswers >= 1 && heroes[i].drops.isEmpty {
                if let drop = TrialLootTable.rollParticipationDrop(for: heroes[i], catalog: catalog, dice: &dice) {
                    heroes[i].drops.append(drop)
                }
            }
        }
    }

    public func mvpSummary() -> TrialTowerMVP {
        let students = heroes.filter { !$0.isHost }
        let dmgTop = students.filter { $0.totalDamageDealt > 0 }.max { ($0.totalDamageDealt, $1.id) < ($1.totalDamageDealt, $0.id) }
        let rightTop = students.filter { $0.rightAnswers > 0 }.max { ($0.rightAnswers, $1.id) < ($1.rightAnswers, $0.id) }
        let revTop = students.filter { $0.revengeCrits > 0 }.max { ($0.revengeCrits, $1.id) < ($1.revengeCrits, $0.id) }
        return TrialTowerMVP(
            topDamageHeroID: dmgTop?.id,
            topDamageAmount: dmgTop?.totalDamageDealt ?? 0,
            topCorrectHeroID: rightTop?.id,
            topCorrectCount: rightTop?.rightAnswers ?? 0,
            topRevengeHeroID: revTop?.id,
            topRevengeCount: revTop?.revengeCrits ?? 0
        )
    }

    // MARK: - Shared Combat Resolution Helpers

    private mutating func performWeaponStrike(
        heroIndex: Int,
        multiplierPercent: Int,
        isExtra: Bool,
        isRevenge: Bool,
        teamCombo: Bool,
        dice: inout MiniGameDice
    ) {
        guard let targetIdx = pickMonsterTargetIndex() else { return }
        let formula = heroes[heroIndex].weaponAttack.dice
        let (values, total, nat20) = roll(formula: formula, dice: &dice)
        var raw = max(0, total + heroes[heroIndex].totalDamageModifier)
        raw = scaleAmount(raw, percent: multiplierPercent, roundUp: isExtra || multiplierPercent != 100)
        if isRevenge { raw *= 2 }
        if teamCombo { raw = (raw * 125 + 99) / 100 }

        let targetID = monsters[targetIdx].id
        let dealt = applyDamage(raw, instantKill: nat20, toMonsterAt: targetIdx)
        heroes[heroIndex].totalDamageDealt += dealt
        lastEvents.append(TrialTowerActionEvent(
            id: UUID().uuidString,
            actorID: heroes[heroIndex].id,
            targetIDs: [targetID],
            kind: isExtra ? .extraStrike : .weaponAttack,
            skillID: heroes[heroIndex].weaponID,
            label: isExtra ? "迅捷连击" : "武器普攻",
            dieSides: formula.sides,
            rolledValues: values,
            naturalTwenty: nat20,
            damage: dealt,
            heal: 0,
            shield: 0,
            isRevengeCrit: isRevenge,
            isTeamCombo: teamCombo
        ))
    }

    private mutating func performSkill(
        heroIndex: Int,
        skillID: String,
        multiplierPercent: Int,
        extraFlatDamage: Int,
        isRevenge: Bool,
        teamCombo: Bool,
        catalog: GameCatalog,
        dice: inout MiniGameDice
    ) throws {
        let skill = try catalog.skill(skillID)
        let isAoEEnemy = skill.target == .enemiesAtNode
        var targetIDs: [String] = []
        var totalDamage = 0
        var totalHeal = 0
        var totalShield = 0
        var firstSides = 0
        var rolledAll: [Int] = []
        var anyNat20 = false

        for effect in skill.effects {
            switch effect.kind {
            case .damage:
                guard let formula = effect.dice else { continue }
                let (values, diceTotal, nat20) = roll(formula: formula, dice: &dice)
                if firstSides == 0 { firstSides = formula.sides }
                rolledAll += values
                if nat20 { anyNat20 = true }
                var amount = max(0, diceTotal + effect.amount + heroes[heroIndex].totalDamageModifier + extraFlatDamage)
                amount = scaleAmount(amount, percent: multiplierPercent, roundUp: true)
                if isRevenge { amount *= 2 }
                if teamCombo { amount = (amount * 125 + 99) / 100 }

                let indices: [Int] = isAoEEnemy
                    ? monsters.indices.filter { monsters[$0].isAlive }
                    : (pickMonsterTargetIndex().map { [$0] } ?? [])
                for idx in indices {
                    let mid = monsters[idx].id
                    if !targetIDs.contains(mid) { targetIDs.append(mid) }
                    let dealt = applyDamage(amount, instantKill: nat20, toMonsterAt: idx)
                    totalDamage += dealt
                    heroes[heroIndex].totalDamageDealt += dealt
                }

            case .heal, .shield, .damageBuff:
                let diceTotal = effect.dice.map { roll(formula: $0, dice: &dice).total } ?? 0
                var amount = max(0, effect.amount + diceTotal)
                if effect.kind != .damageBuff {
                    amount = scaleAmount(amount, percent: multiplierPercent, roundUp: true)
                    if isRevenge { amount *= 2 }
                }
                let recipientIndices: [Int]
                if effect.scope == .caster || skill.target == .selfOnly {
                    recipientIndices = [heroIndex]
                } else if skill.target == .alliesAtNode {
                    recipientIndices = heroes.indices.filter { heroes[$0].isAlive }
                } else {
                    recipientIndices = [pickLowestHPHeroIndex() ?? heroIndex]
                }
                for idx in recipientIndices where heroes[idx].isAlive {
                    if !targetIDs.contains(heroes[idx].id) { targetIDs.append(heroes[idx].id) }
                    switch effect.kind {
                    case .heal:
                        let before = heroes[idx].hp
                        heroes[idx].hp = min(heroes[idx].maxHP, before + amount)
                        totalHeal += heroes[idx].hp - before
                    case .shield:
                        if amount > heroes[idx].shield {
                            totalShield += amount - heroes[idx].shield
                            heroes[idx].shield = amount
                        }
                    case .damageBuff:
                        if amount >= heroes[idx].damageBuff || heroes[idx].damageBuffRounds == 0 {
                            heroes[idx].damageBuff = amount
                            heroes[idx].damageBuffRounds = max(1, effect.rounds)
                        }
                    case .damage:
                        break
                    }
                }
            }
        }

        lastEvents.append(TrialTowerActionEvent(
            id: UUID().uuidString,
            actorID: heroes[heroIndex].id,
            targetIDs: targetIDs,
            kind: .skillCast,
            skillID: skillID,
            label: skill.name,
            dieSides: firstSides,
            rolledValues: rolledAll,
            naturalTwenty: anyNat20,
            damage: totalDamage,
            heal: totalHeal,
            shield: totalShield,
            isRevengeCrit: isRevenge,
            isTeamCombo: teamCombo
        ))
    }

    private mutating func performMonsterAction(monsterIndex: Int, catalog: GameCatalog, dice: inout MiniGameDice) throws {
        let monster = monsters[monsterIndex]
        let aliveHeroIndices = heroes.indices.filter { heroes[$0].isAlive }
        guard !aliveHeroIndices.isEmpty else { return }

        // Evaluate available monster skills cleanly matching GameEngine's priority/AI conditions.
        var skillCandidates: [(priority: Int, skill: SkillDefinition)] = []
        for sid in monster.skills {
            guard let skill = try? catalog.skill(sid) else { continue }
            switch skill.condition {
            case .always:
                break
            case .shieldEmpty:
                guard monster.shield == 0 else { continue }
            case .healthHalfOrLess:
                guard monster.hp * 2 <= monster.maxHP else { continue }
            case .twoEnemiesAtNode:
                guard aliveHeroIndices.count >= 2 else { continue }
            }
            if skill.effects.allSatisfy({ $0.kind == .heal }), monster.hp >= monster.maxHP { continue }
            if skill.target == .ally && monsters.filter({ $0.isAlive && $0.id != monster.id }).isEmpty { continue }
            skillCandidates.append((skill.priority, skill))
        }

        if let minPriority = skillCandidates.map(\.priority).min() {
            let matching = skillCandidates.filter { $0.priority == minPriority }
            let chosen = matching[dice.roll(matching.count) - 1].skill
            var totalDmg = 0
            var totalHeal = 0
            var totalShield = 0
            var targetIDs: [String] = []
            var firstSides = 0
            var rolledAll: [Int] = []
            var anyNat20 = false

            for effect in chosen.effects {
                switch effect.kind {
                case .damage:
                    guard let formula = effect.dice else { continue }
                    let (vals, diceTotal, nat20) = roll(formula: formula, dice: &dice)
                    if firstSides == 0 { firstSides = formula.sides }
                    rolledAll += vals
                    if nat20 { anyNat20 = true }
                    let dmg = max(0, diceTotal + effect.amount + monster.damageBonus + (monster.damageBuffRounds > 0 ? monster.damageBuff : 0))
                    let indices: [Int] = chosen.target == .enemiesAtNode
                        ? aliveHeroIndices
                        : [aliveHeroIndices[dice.roll(aliveHeroIndices.count) - 1]]
                    for hi in indices where heroes[hi].isAlive {
                        if !targetIDs.contains(heroes[hi].id) { targetIDs.append(heroes[hi].id) }
                        totalDmg += applyDamage(dmg, instantKill: nat20, toHeroAt: hi)
                    }
                case .heal:
                    let val = effect.amount + (effect.dice.map { roll(formula: $0, dice: &dice).total } ?? 0)
                    let idx = chosen.target == .ally
                        ? (monsters.indices.filter { $0 != monsterIndex && monsters[$0].isAlive }.first ?? monsterIndex)
                        : monsterIndex
                    let before = monsters[idx].hp
                    monsters[idx].hp = min(monsters[idx].maxHP, before + val)
                    totalHeal += monsters[idx].hp - before
                    if !targetIDs.contains(monsters[idx].id) { targetIDs.append(monsters[idx].id) }
                case .shield:
                    let val = effect.amount + (effect.dice.map { roll(formula: $0, dice: &dice).total } ?? 0)
                    let indices: [Int] = chosen.target == .alliesAtNode ? monsters.indices.filter { monsters[$0].isAlive } : [monsterIndex]
                    for idx in indices {
                        if val > monsters[idx].shield {
                            totalShield += val - monsters[idx].shield
                            monsters[idx].shield = val
                        }
                        if !targetIDs.contains(monsters[idx].id) { targetIDs.append(monsters[idx].id) }
                    }
                case .damageBuff:
                    let indices: [Int] = chosen.target == .alliesAtNode ? monsters.indices.filter { monsters[$0].isAlive } : [monsterIndex]
                    for idx in indices {
                        if effect.amount >= monsters[idx].damageBuff || monsters[idx].damageBuffRounds == 0 {
                            monsters[idx].damageBuff = effect.amount
                            monsters[idx].damageBuffRounds = max(1, effect.rounds)
                        }
                        if !targetIDs.contains(monsters[idx].id) { targetIDs.append(monsters[idx].id) }
                    }
                }
            }
            lastEvents.append(TrialTowerActionEvent(
                id: UUID().uuidString, actorID: monster.id, targetIDs: targetIDs, kind: .enemySkill,
                skillID: chosen.id, label: chosen.name, dieSides: firstSides, rolledValues: rolledAll,
                naturalTwenty: anyNat20, damage: totalDmg, heal: totalHeal, shield: totalShield,
                isRevengeCrit: false, isTeamCombo: false
            ))
            return
        }

        // Default basic attack against random alive hero
        let heroIdx = aliveHeroIndices[dice.roll(aliveHeroIndices.count) - 1]
        let formula = monster.attack.dice
        let (vals, total, nat20) = roll(formula: formula, dice: &dice)
        let dmg = max(0, total + monster.damageBonus + (monster.damageBuffRounds > 0 ? monster.damageBuff : 0))
        let dealt = applyDamage(dmg, instantKill: nat20, toHeroAt: heroIdx)
        lastEvents.append(TrialTowerActionEvent(
            id: UUID().uuidString, actorID: monster.id, targetIDs: [heroes[heroIdx].id], kind: .enemyAttack,
            skillID: nil, label: "\(monster.name) 攻击", dieSides: formula.sides, rolledValues: vals,
            naturalTwenty: nat20, damage: dealt, heal: 0, shield: 0, isRevengeCrit: false, isTeamCombo: false
        ))
    }

    private func chooseOffensiveClassSkill(for hero: TrialTowerHero, catalog: GameCatalog) -> String {
        let aliveEnemies = monsters.filter(\.isAlive).count
        let scored = hero.classSkills.compactMap { sid -> (id: String, score: Double)? in
            guard let def = try? catalog.skill(sid),
                  let dmgEff = def.effects.first(where: { $0.kind == .damage }),
                  let d = dmgEff.dice else { return nil }
            let singleAvg = Double(d.count) * Double(d.sides + 1) / 2.0 + Double(d.flat + dmgEff.amount)
            let targets = def.target == .enemiesAtNode ? Double(max(1, aliveEnemies)) : 1.0
            let selfUtility = Double(def.effects.filter { $0.kind != .damage }.map(\.amount).reduce(0, +)) * 0.35
            return (sid, singleAvg * targets + selfUtility)
        }
        return scored.max(by: { $0.score < $1.score })?.id ?? hero.classSkills[0]
    }

    private func chooseSupportClassSkill(for hero: TrialTowerHero, catalog: GameCatalog) -> String {
        let injuredExists = heroes.contains { $0.isAlive && $0.hp < $0.maxHP }
        let partySkills = hero.classSkills.compactMap { sid -> SkillDefinition? in
            guard let def = try? catalog.skill(sid) else { return nil }
            let hasSupport = def.effects.contains { $0.kind == .heal || $0.kind == .shield || $0.kind == .damageBuff }
            return (hasSupport && def.target != .selfOnly && def.target != .enemy) ? def : nil
        }
        let ordered = partySkills.sorted { a, b in
            func weight(_ s: SkillDefinition) -> Int {
                let heal = s.effects.filter { $0.kind == .heal }.map(\.amount).reduce(0, +)
                let shield = s.effects.filter { $0.kind == .shield }.map(\.amount).reduce(0, +)
                let buff = s.effects.filter { $0.kind == .damageBuff }.map(\.amount).reduce(0, +) * 3
                let partyMult = s.target == .alliesAtNode ? 2 : 1
                return (injuredExists ? heal * 2 + shield + buff : shield + buff) * partyMult
            }
            return weight(a) < weight(b)
        }
        return ordered.last?.id ?? hero.classSkills.last ?? hero.classSkills[0]
    }

    private func chooseUltimateClassSkill(for hero: TrialTowerHero, catalog: GameCatalog) -> String {
        if hero.isSupportClass {
            let offensive = chooseOffensiveClassSkill(for: hero, catalog: catalog)
            if let def = try? catalog.skill(offensive), def.effects.contains(where: { $0.kind == .damage }),
               (def.target == .enemiesAtNode || (def.effects.first(where: { $0.kind == .damage })?.dice?.sides ?? 0) >= 8) {
                return offensive
            }
            return chooseSupportClassSkill(for: hero, catalog: catalog)
        }
        return chooseOffensiveClassSkill(for: hero, catalog: catalog)
    }

    private func pickMonsterTargetIndex() -> Int? {
        monsters.indices.filter { monsters[$0].isAlive }.min {
            let a = monsters[$0], b = monsters[$1]
            if a.hp != b.hp { return a.hp < b.hp }
            return a.id < b.id
        }
    }

    private func pickLowestHPHeroIndex() -> Int? {
        heroes.indices.filter { heroes[$0].isAlive }.min {
            let ra = Double(heroes[$0].hp) / Double(max(1, heroes[$0].maxHP))
            let rb = Double(heroes[$1].hp) / Double(max(1, heroes[$1].maxHP))
            return ra != rb ? ra < rb : heroes[$0].id < heroes[$1].id
        }
    }

    private mutating func applyDamage(_ rawAmount: Int, instantKill: Bool, toMonsterAt index: Int) -> Int {
        guard monsters.indices.contains(index), monsters[index].isAlive else { return 0 }
        let oldHP = monsters[index].hp
        let oldShield = monsters[index].shield
        if instantKill {
            monsters[index].shield = 0
            monsters[index].hp = 0
            return oldHP + oldShield
        }
        let absorbed = min(oldShield, rawAmount)
        monsters[index].shield -= absorbed
        let hpLoss = min(oldHP, max(0, rawAmount - absorbed))
        monsters[index].hp = oldHP - hpLoss
        if !monsters[index].isAlive {
            monsters[index].shield = 0
            monsters[index].damageBuff = 0
        }
        return hpLoss + absorbed
    }

    private mutating func applyDamage(_ rawAmount: Int, instantKill: Bool, toHeroAt index: Int) -> Int {
        guard heroes.indices.contains(index), heroes[index].isAlive else { return 0 }
        let oldHP = heroes[index].hp
        let oldShield = heroes[index].shield
        if instantKill {
            heroes[index].shield = 0
            heroes[index].hp = 0
            return oldHP + oldShield
        }
        let absorbed = min(oldShield, rawAmount)
        heroes[index].shield -= absorbed
        let hpLoss = min(oldHP, max(0, rawAmount - absorbed))
        heroes[index].hp = oldHP - hpLoss
        if !heroes[index].isAlive {
            heroes[index].shield = 0
            heroes[index].damageBuff = 0
            heroes[index].damageBuffRounds = 0
        }
        return hpLoss + absorbed
    }

    private mutating func tickBuffs() {
        for i in heroes.indices where heroes[i].damageBuffRounds > 0 {
            heroes[i].damageBuffRounds -= 1
            if heroes[i].damageBuffRounds == 0 { heroes[i].damageBuff = 0 }
        }
        for i in monsters.indices where monsters[i].damageBuffRounds > 0 {
            monsters[i].damageBuffRounds -= 1
            if monsters[i].damageBuffRounds == 0 { monsters[i].damageBuff = 0 }
        }
    }

    private func scaleAmount(_ amount: Int, percent: Int, roundUp: Bool) -> Int {
        guard amount > 0 else { return 0 }
        if percent == 100 { return amount }
        if roundUp { return max(1, (amount * percent + 99) / 100) }
        return max(1, (amount * percent + 50) / 100)
    }

    private func roll(formula: DiceFormula, dice: inout MiniGameDice) -> (values: [Int], total: Int, naturalTwenty: Bool) {
        let count = max(1, formula.count)
        let values = (0..<count).map { _ in dice.roll(formula.sides) }
        let total = values.reduce(0, +) + formula.flat
        let nat20 = formula.sides == 20 && values.contains(20)
        return (values, total, nat20)
    }
}
