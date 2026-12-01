import Foundation

/// Unified participant-count scaling shared by the main-map PVE encounters and the Endless Trial Tower.
/// Baseline anchor is 2 participants + `.normal` difficulty = 100% (1.00×), keeping original 2-player balance untouched.
public enum PartyScaling {
    public static func clampedParticipants(_ count: Int) -> Int { min(7, max(1, count)) }

    /// Monster max-HP multiplier in percent: 70% for 1, 100% for 2, +35% per extra participant up to 275% for 7.
    public static func hpPercent(participants n: Int) -> Int {
        let k = clampedParticipants(n)
        return k <= 1 ? 70 : 100 + (k - 2) * 35
    }

    /// Monster starting shield multiplier in percent: halfway between 100% and `hpPercent(n)` (85%..187%).
    public static func shieldPercent(participants n: Int) -> Int {
        100 + (hpPercent(participants: n) - 100) / 2
    }

    /// Flat monster damage adjustment for participant count; positive bonuses halve when fighting >= 2 monsters.
    public static func damageBonus(participants n: Int, enemyCount: Int) -> Int {
        let k = clampedParticipants(n)
        let raw = k <= 1 ? -1 : (k <= 3 ? 0 : (k <= 5 ? 1 : 2))
        return (enemyCount >= 2 && raw > 0) ? raw / 2 : raw
    }

    /// Endless Trial Tower two-stage floor HP percent: floors 1–8 add +5%/floor; floor 9+ adds +15%/floor.
    public static func towerFloorHPPercent(floor: Int) -> Int {
        let f = max(1, floor)
        return f <= 8 ? 100 + (f - 1) * 5 : 135 + (f - 8) * 15
    }

    /// Endless Trial Tower two-stage floor flat damage bonus: floors 1–8 add +1 every 2 floors; floor 9+ adds +1/floor.
    public static func towerFloorDamageBonus(floor: Int) -> Int {
        let f = max(1, floor)
        return f <= 8 ? (f - 1) / 2 : 3 + (f - 8)
    }

    static func scaledValue(_ base: Int, percentA: Int, percentB: Int) -> Int {
        max(1, (base * percentA * percentB + 5_000) / 10_000)
    }

    static func scaledValue(_ base: Int, percentA: Int, percentB: Int, percentC: Int) -> Int {
        max(1, (base * percentA * percentB * percentC + 500_000) / 1_000_000)
    }
}

/// Teacher-set challenge. Only monsters change: their maximum health & initial shield are scaled and a flat bonus
/// is added to every attack and damage skill they use. Players, items, rewards and prices are untouched.
/// `nil` in a save means the original numbers (`normal`).
public enum GameDifficulty: String, Codable, CaseIterable, Equatable {
    case easy, normal, hard, nightmare
    public var title: String {
        switch self { case .easy: return "简单"; case .normal: return "标准"; case .hard: return "困难"; case .nightmare: return "噩梦" }
    }
    /// Monster maximum health, in percent of the catalog value.
    public var healthPercent: Int {
        switch self { case .easy: return 75; case .normal: return 100; case .hard: return 150; case .nightmare: return 200 }
    }
    /// Monster initial shield, in percent of the catalog value.
    public var shieldPercent: Int {
        switch self { case .easy: return 75; case .normal: return 100; case .hard: return 125; case .nightmare: return 150 }
    }
    /// Flat damage added to monster attacks and damage skills (the engine never deals below 0).
    public var damageBonus: Int {
        switch self { case .easy: return -1; case .normal: return 0; case .hard: return 2; case .nightmare: return 4 }
    }
    /// Converged Endless Trial Tower base HP percent (prevents early walling at higher difficulties).
    public var towerHealthPercent: Int {
        switch self { case .easy: return 80; case .normal: return 100; case .hard: return 130; case .nightmare: return 160 }
    }
    /// Converged Endless Trial Tower base flat damage modifier.
    public var towerDamageBonus: Int {
        switch self { case .easy: return -1; case .normal: return 0; case .hard: return 1; case .nightmare: return 2 }
    }
    public var summary: String {
        "怪物生命 \(healthPercent)% · 护盾 \(shieldPercent)% · 伤害 \(damageBonus >= 0 ? "+" : "")\(damageBonus)"
    }
    /// The monster's attributes at this difficulty & active fighter count (defaults to 2-player baseline).
    public func monsterAttributes(_ base: Attributes, participants: Int = 2, enemyCount: Int = 1) -> Attributes {
        var value = base
        value.maximumHealth = PartyScaling.scaledValue(base.maximumHealth, percentA: healthPercent, percentB: PartyScaling.hpPercent(participants: participants))
        value.damage = base.damage + damageBonus + PartyScaling.damageBonus(participants: participants, enemyCount: enemyCount)
        return value
    }
    /// Initial shield on main map (default `participants = 2`) or upon entering PVE battle.
    public func scaledShield(_ baseShield: Int, participants: Int = 2) -> Int {
        guard baseShield > 0 else { return 0 }
        return PartyScaling.scaledValue(baseShield, percentA: shieldPercent, percentB: PartyScaling.shieldPercent(participants: participants))
    }
    /// Tower monster attributes on a given floor for the participating party count.
    public func towerMonsterAttributes(_ base: Attributes, floor: Int, participants: Int, enemyCount: Int) -> Attributes {
        var value = base
        value.maximumHealth = PartyScaling.scaledValue(
            base.maximumHealth,
            percentA: towerHealthPercent,
            percentB: PartyScaling.hpPercent(participants: participants),
            percentC: PartyScaling.towerFloorHPPercent(floor: floor)
        )
        value.damage = base.damage + towerDamageBonus + PartyScaling.damageBonus(participants: participants, enemyCount: enemyCount) + PartyScaling.towerFloorDamageBonus(floor: floor)
        return value
    }
    /// Tower monster initial shield on a given floor for the participating party count.
    public func towerMonsterShield(_ baseShield: Int, floor: Int, participants: Int) -> Int {
        guard baseShield > 0 else { return 0 }
        return PartyScaling.scaledValue(
            baseShield,
            percentA: shieldPercent,
            percentB: PartyScaling.shieldPercent(participants: participants),
            percentC: PartyScaling.towerFloorHPPercent(floor: floor)
        )
    }
}

public extension GameState {
    var effectiveDifficulty: GameDifficulty { difficulty ?? .normal }
}

extension Evaluation {
    /// Re-derives every monster from its catalog numbers at the new level. Wounded monsters keep the same share
    /// of their health; defeated ones stay defeated. Only outside battle.
    mutating func setDifficulty(_ level: GameDifficulty) throws {
        guard state.battle == nil else { throw GameError("请在战斗外调整难度。") }
        let previous = state.effectiveDifficulty
        for (id, monster) in state.units where monster.kind == .monster {
            var unit = monster
            let definition = try catalog.monster(unit.templateID)
            let old = try GameRules.attributes(unit, catalog: catalog).maximumHealth
            unit.baseAttributes = level.monsterAttributes(definition.attributes)
            let new = try GameRules.attributes(unit, catalog: catalog).maximumHealth
            if unit.isAlive {
                unit.health = min(new, max(1, (unit.health * new + old / 2) / max(1, old)))
                if unit.shield > 0 {
                    let oldShield = max(1, previous.scaledShield(definition.shield))
                    let newShield = level.scaledShield(definition.shield)
                    unit.shield = min(newShield, max(1, (unit.shield * newShield + oldShield / 2) / oldShield))
                }
            }
            state.units[id] = unit
        }
        state.difficulty = level == .normal ? nil : level
        events.append(GameEvent("difficulty", detail: level.rawValue))
    }
    /// A freshly placed monster at the journey's difficulty (2-player map baseline).
    func scaledMonster(_ monster: GameUnit) throws -> GameUnit {
        var unit = monster
        let definition = try catalog.monster(unit.templateID)
        unit.baseAttributes = state.effectiveDifficulty.monsterAttributes(definition.attributes)
        unit.health = unit.baseAttributes.maximumHealth
        unit.shield = state.effectiveDifficulty.scaledShield(definition.shield)
        return unit
    }
}
