import Foundation

public struct RankingRow: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var score: Int
    public var rank: Int
}

public struct TeamStanding: Equatable, Identifiable {
    public var id: String
    public var name: String
    public var memberIDs: [String]
    public var totalScore: Int
    public var averageScore: Double
    public var totalCoins: Int
    /// Shared by teams with the same average.
    public var rank: Int
}

public enum GameRules {
    public static func attributes(_ unit: GameUnit, catalog: GameCatalog) throws -> Attributes {
        var value = unit.baseAttributes
        for id in unit.equipment.itemIDs { value = try value.adding(catalog.item(id).attributes) }
        for set in catalog.sets {
            let count = unit.equipment.itemIDs.filter { set.items.contains($0) }.count
            if count >= 2 { value = try value.adding(set.twoPieces) }
            if count >= 3 { value = try value.adding(set.threePieces) }
        }
        if let buff = unit.damageBuff { value.damage = try checkedAdd(value.damage, buff.amount) }
        try GameCatalog.validateBase(value)
        return value
    }
    public static func skills(_ unit: GameUnit, catalog: GameCatalog) throws -> [String] {
        var result = try unit.kind == .player ? catalog.playerClass(unit.templateID).skills : catalog.monster(unit.templateID).skills
        for set in catalog.sets where set.items.allSatisfy(unit.equipment.itemIDs.contains) { result.append(set.skill) }
        return result
    }
    public static func attack(_ unit: GameUnit, catalog: GameCatalog) throws -> AttackDefinition {
        if unit.kind == .monster { return try catalog.monster(unit.templateID).attack }
        guard let weapon = unit.equipment.weapon, let attack = try catalog.item(weapon).attack else { throw GameError("角色没有可用于普攻的武器。") }
        return attack
    }
    public static func refill(_ unit: inout GameUnit, catalog: GameCatalog) throws {
        let stats = try attributes(unit, catalog: catalog)
        unit.ap = min(stats.maximumAP, max(unit.ap, stats.baseAP))
    }
    public static func faction(_ unit: GameUnit, in state: GameState) -> String {
        if state.battle?.kind == .freeForAll { return unit.id }
        if unit.kind == .monster { return "monsters" }
        return unit.teamID ?? unit.id
    }
    public static func allies(_ first: GameUnit, _ second: GameUnit, in state: GameState) -> Bool {
        if first.id == second.id { return true }
        if state.battle?.kind == .freeForAll { return false }
        if first.kind != second.kind { return false }
        if first.kind == .monster { return true }
        return first.teamID != nil && first.teamID == second.teamID
    }
    public static func enemies(_ first: GameUnit, _ second: GameUnit, in state: GameState) -> Bool {
        switch state.battle?.kind {
        case .freeForAll: return first.id != second.id && first.kind == .player && second.kind == .player
        case .teamPvp: return first.kind == .player && second.kind == .player && faction(first, in: state) != faction(second, in: state)
        case .pve, nil: return first.kind != second.kind
        }
    }
    public static func rankings(_ entries: [(String, String, Int)]) -> [RankingRow] {
        let ordered = entries.sorted { $0.2 == $1.2 ? $0.0 < $1.0 : $0.2 > $1.2 }
        var previous: Int?, rank = 0
        return ordered.enumerated().map { index, entry in
            if previous != entry.2 { rank = index + 1; previous = entry.2 }
            return RankingRow(id: entry.0, name: entry.1, score: entry.2, rank: rank)
        }
    }
    public static func teamRankings(_ state: GameState) throws -> [RankingRow] {
        try rankings(state.teams.map { team in
            let score = try state.players.filter { $0.teamID == team.id }.reduce(0) { try checkedAdd($0, $1.score) }
            return (team.id, team.name, score)
        })
    }
    /// Team scoreboard: each team with students in it, ranked by average student score (ties: higher total, then
    /// more coins, then id). The teacher's own seat (host) is left out so it does not tip a team's average.
    public static func teamStandings(_ state: GameState) -> [TeamStanding] {
        let rows = state.teams.compactMap { team -> TeamStanding? in
            let members = state.players.filter { $0.teamID == team.id && !$0.host }
            guard !members.isEmpty else { return nil }
            let total = members.reduce(0) { $0 + $1.score }, coins = members.reduce(0) { $0 + $1.coins }
            return TeamStanding(id: team.id, name: team.name, memberIDs: members.map(\.id), totalScore: total,
                                averageScore: Double(total) / Double(members.count), totalCoins: coins, rank: 0)
        }.sorted { ($0.averageScore, $0.totalScore, $0.totalCoins, $1.id) > ($1.averageScore, $1.totalScore, $1.totalCoins, $0.id) }
        var result: [TeamStanding] = [], rank = 0
        for (index, var row) in rows.enumerated() {
            if index == 0 || abs(rows[index - 1].averageScore - row.averageScore) > 1e-9 { rank = index + 1 }
            row.rank = rank; result.append(row)
        }
        return result
    }
}

extension GameState {
    public func validate(catalog: GameCatalog) throws {
        try map.validate()
        for node in map.nodes where node.siteConfiguration != nil {try CampaignSiteRules.validatePrices(node:node,seed:map.seed,catalog:catalog)}
        let teamIDs = Set(teams.map(\.id)), nodeIDs = Set(map.nodes.map(\.id))
        guard formatVersion == 1, !gameID.isEmpty, (1...7).contains(players.count),
              teamIDs.count == teams.count, remainingSeconds.isFinite, remainingSeconds >= 0,
              random.cursor >= 0, random.cursor <= random.scripted.count else { throw GameError("本局状态或计时、随机状态无效。") }
        if let value = random.damageD20Override, !(1...20).contains(value) { throw GameError("验证骰值无效。") }
        for (key, unit) in units {
            try unit.appearance?.validate()
            let stats = try GameRules.attributes(unit, catalog: catalog)
            guard key == unit.id, !unit.id.isEmpty, !unit.name.isEmpty, nodeIDs.contains(unit.nodeID),
                  (0...stats.maximumHealth).contains(unit.health), unit.shield >= 0,
                  (0...stats.maximumAP).contains(unit.ap), unit.coins >= 0, unit.canActFromRound >= 1,
                  unit.teamID.map(teamIDs.contains) ?? true else { throw GameError("角色资源、队伍或位置无效：\(unit.name)") }
            if unit.kind == .player { _ = try catalog.playerClass(unit.templateID) }
            else { _ = try catalog.monster(unit.templateID) }
            for slot in ItemSlot.allCases {
                if let id = unit.equipment[slot], try catalog.item(id).slot != slot { throw GameError("装备槽位不匹配。") }
            }
            for (id, count) in unit.inventory { _ = try catalog.item(id); guard count > 0 else { throw GameError("背包不能保存非正数量。") } }
            for (id, used) in unit.skillUses {
                let skill = try catalog.skill(id)
                guard used >= 0, skill.uses.map({ used <= $0 }) ?? true else { throw GameError("技能已用次数无效。") }
            }
            if let buff = unit.damageBuff {
                guard buff.amount >= 0, buff.roundsLeft >= 1, buff.appliedRound >= 0 else { throw GameError("临时增益无效。") }
            }
            if !unit.isAlive && (unit.shield != 0 || unit.damageBuff != nil) { throw GameError("倒地单位不能保留护盾或临时增益。") }
        }
        for team in teams {
            guard !team.id.isEmpty, team.coins >= 0 else { throw GameError("队伍仓库无效。") }
            for (id, count) in team.inventory { _ = try catalog.item(id); guard count > 0 else { throw GameError("仓库物品数量无效。") } }
        }
        for node in map.nodes {
            if let reward = node.reward {
                guard reward.coins >= 0, reward.score >= 0 else { throw GameError("地点奖励无效。") }
                for (id, count) in reward.items { _ = try catalog.item(id); guard count > 0 else { throw GameError("地点道具奖励无效。") } }
            }
        }
        if let battle {
            for (monster, target) in battle.monsterTargets ?? [:] {
                guard units[monster]?.kind == .monster, units[target]?.kind == .player else { throw GameError("怪物选敌记录无效。") }
            }
            let queue = Set(battle.queue)
            let expected: GamePhase = battle.kind == .pve ? .pve : battle.kind == .teamPvp ? .teamPvp : .freeForAll
            // Every player of a fighting team is in the queue (a campaign duel only takes those on the node).
            let fightingTeams = Set(battle.queue.compactMap { units[$0] }.filter { $0.kind == .player }.map { $0.teamID ?? "" })
            let mustJoin = battle.duel == true ? [] : players.filter { battle.kind != .pve || fightingTeams.isEmpty || fightingTeams.contains($0.teamID ?? "") }.map(\.id)
            guard phase == expected, battle.round >= 1, queue.count == battle.queue.count,
                  Set(mustJoin).isSubset(of: queue), battle.acted.isSubset(of: queue),
                  battle.queue.allSatisfy({ units[$0] != nil }), battle.current.map(queue.contains) ?? true,
                  Set(battle.initiatives.map(\.unitID)).count == battle.initiatives.count,
                  battle.initiatives.allSatisfy({ queue.contains($0.unitID) && (1...20).contains($0.value) }) else {
                throw GameError("战斗阶段或固定队列无效。")
            }
        } else if [.pve, .teamPvp, .freeForAll].contains(phase) { throw GameError("战斗阶段缺少战斗状态。") }
        _ = try GameRules.teamRankings(self)
    }
}

public enum ActionTarget: Codable, Equatable { case unit(String), node(Int) }
public struct ResourceReward: Codable, Equatable {
    public var coins: Int
    public var ap: Int
    public var score: Int
    public var items: [String: Int]
    public init(coins: Int = 0, ap: Int = 0, score: Int = 0, items: [String: Int] = [:]) {
        self.coins = coins; self.ap = ap; self.score = score; self.items = items
    }
}
public struct ResourcePatch: Codable, Equatable {
    public var health: Int?
    public var shield: Int?
    public var ap: Int?
    public var coins: Int?
    public var score: Int?
    public init(health: Int? = nil, shield: Int? = nil, ap: Int? = nil, coins: Int? = nil, score: Int? = nil) {
        self.health = health; self.shield = shield; self.ap = ap; self.coins = coins; self.score = score
    }
}
public enum GameCommand: Codable, Equatable {
    case campaignMove(actors:[String],node:Int)
    case configureCampaignSite(node:Int,configuration:CampaignSiteConfiguration)
    case tradeCampaignSite(actor:String,item:String,buy:Bool)
    case resolveCampaignSite(actor:String,accept:Bool)
    case interactCampaignNode(actors:[String])
    case refillCampaignMovement(actors:[String],coins:Int,manual:Bool)
    case monsterStep
    case editPlayer(unit:String,value:TeacherPlayerEdit)
    case grantPlayerResources(actors:[String],ap:Int,coins:Int)
    /// Picture-book grant: coins to each player; `movement` steps go to their teams' movement bars (kept by the campaign layer).
    case grantPlayerSupplies(actors:[String],movement:Int,coins:Int)
    /// The book grant bar: movement steps (to each team's bar), coins and points to each player, in one operation.
    case grantPlayerRewards(actors:[String],movement:Int,coins:Int,score:Int)
    /// One teammate hands coins and/or an item (from the pack, never worn gear) to another; exploration only.
    case givePlayerResource(from:String,to:String,coins:Int,item:String?,count:Int)
    /// Two teams met on a node: they fight once (per pair) as a team duel.
    case startCampaignDuel(node:Int,teams:[String])
    /// GM: every team pair may duel again.
    case resetDuelLimits
    case editResources(unit: String, value: ResourcePatch)
    case startBattle(kind: BattleKind, monsters: [String])
    case move(actors: [String], path: [Int])
    case attack(actor: String, target: String)
    case cast(actor: String, skill: String, target: ActionTarget?)
    case useItem(actor: String, item: String, target: String)
    case rescue(actor: String, target: String)
    case endTurn(actor: String, timedOut: Bool)
    case joinMonster(String)
    case reward(actors: [String], value: ResourceReward)
    case setHealth(unit: String, value: Int, killer: String?)
    case revive(String)
    case equip(unit: String, slot: ItemSlot, item: String?)
    case configureTeams(names:[String:String],members:[String:String])
    case mergeTeams(source:String,destination:String)
    case transferTeamResource(from:TeamResourceOwner,to:TeamResourceOwner,coins:Int,item:String?,count:Int)
    case teacherTransferTeamResource(from:TeamResourceOwner,to:TeamResourceOwner,coins:Int,item:String?,count:Int)
    case addHost(id:String,name:String,classID:String,team:String,node:Int,appearance:PlayerAppearance?=nil)
    case applyPlayerProfile(unit:String,name:String,appearance:PlayerAppearance)
    /// Someone comes on at any time on the chosen side: a student (seats p1–p6, up to six) or the teacher's own hero
    /// (seat p7, never a student seat), with a name, class, look and - for the teacher - preset gear (given, not taken
    /// from a bag; empty slots keep the class start). Outside battle they stand with that team at `node`; in a battle
    /// they join it at once (PVE: with the players; team duel: on `team`'s side) and may act this round.
    case playerEnter(unit:String,name:String,classID:String,team:String,node:Int,appearance:PlayerAppearance?,loadout:Equipment)
    /// Someone leaves the game at any time, also mid-battle (not on their own turn; at least one student stays).
    case playerLeave(unit:String)
    case changeTeam(unit: String, team: String)
    /// Mid-trip: the player joins another team and stands where that team stands (outside battle).
    case movePlayerToTeam(unit: String, team: String)
    /// Mid-trip: the player leaves the game (outside battle; at least one student stays).
    case removePlayer(unit: String)
    case reorderQueue([String])
    case finishBattle(winner: String?, byScore: Bool)
    case refillExploration
    case configureNodeEncounter(node: Int, monsterTemplates: [String])
    case configureNodeReward(node: Int, reward: NodeReward)
    case resetNodeReward(node: Int)
    case setDifficulty(GameDifficulty)
    /// GM: what one monster drops for one student when it falls (nil: back to the catalog drops). Teammates keep
    /// the catalog drops. Allowed in and out of battle.
    case setMonsterDrops(unit: String, student: String, drops: [DropDefinition]?)
    /// Cleared places come back with new contents (`reason`: why, for the history list).
    case refreshNodes([NodeRefresh], reason: String)
    /// The whole party fell in a PVE fight: the fight ends and everyone gets back up on the map with 1 health.
    case retreatAfterDefeat
    /// One spin of the shop prize wheel (tier 0…2).
    case campaignLottery(actor: String, tier: Int)
    /// A free spin of the shop prize wheel given as a prize (a classroom mini-game win); the teacher picks the tier.
    case rewardLottery(actor: String, tier: Int)
    /// One spin of a teacher-made wheel: its prizes and weights travel with the command, so it replays as spun.
    case customWheel(actor: String, wheel: CustomWheel)
    /// A quiz event answered (right or wrong) by the class for this actor.
    case answerCampaignQuiz(actor: String, correct: Bool, coins: Int)
    /// One student's recorded answer at a quiz event (graded by the campaign layer, paid here).
    case recordCampaignQuiz(QuizRecord)
    /// The teacher corrected a recorded answer (what was said and whether it was right); rewards already paid stay.
    case editQuizRecord(index: Int, picks: [Int?], correct: [Bool])
    /// The teacher took out an answer recorded by mistake; rewards already paid stay.
    case removeQuizRecord(index: Int)
}
public struct DiceResult: Codable, Equatable {
    public var source: String
    public var formula: DiceFormula
    public var values: [Int]
    public var total: Int
    public var naturalTwenty: Bool
}
public struct GameEvent: Codable, Equatable {
    public var kind: String
    public var actor: String?
    public var target: String?
    public var amount: Int
    public var detail: String
    public init(_ kind: String, actor: String? = nil, target: String? = nil, amount: Int = 0, detail: String = "") {
        self.kind = kind; self.actor = actor; self.target = target; self.amount = amount; self.detail = detail
    }
}
public struct OperationReceipt: Codable, Equatable, Identifiable {
    public var id: String
    public var sequence: Int
    public var command: GameCommand
    public var dice: [DiceResult]
    public var events: [GameEvent]
    public var before: GameState
    public var after: GameState
}

public struct GameArchive: Codable, Equatable {
    public var formatVersion: Int = 1
    public var catalog: GameCatalog
    public var state: GameState
    public var history: [OperationReceipt]
    public init(catalog: GameCatalog, state: GameState, history: [OperationReceipt]) { self.catalog = catalog; self.state = state; self.history = history }
    /// `fullHistory: false` checks every history entry's order and game, but the before/after states only of the
    /// newest one (the others were checked when they were made or read). Saving uses it; reading checks everything.
    public func validate(fullHistory: Bool = true) throws {
        try catalog.validate(); try state.validate(catalog: catalog)
        guard formatVersion == 1, Set(history.map(\.id)).count == history.count else { throw GameError("操作历史版本或ID无效。") }
        for (index, entry) in history.enumerated() {
            guard !entry.id.isEmpty, entry.sequence == index + 1,
                  entry.before.gameID == state.gameID, entry.after.gameID == state.gameID else { throw GameError("操作历史不属于同一局或序号无效。") }
            if fullHistory || index == history.count - 1 { try entry.before.validate(catalog: catalog); try entry.after.validate(catalog: catalog) }
        }
    }

    // A long class keeps hundreds of entries, each with the whole state before and after (the answer log alone is
    // tens of KB and grows with every answer). On disk each history state is stored as a change from the state
    // before it: only the characters that changed, and the answer log as "keep the first k answers, then these".
    // An entry's `before` is left out when it is the previous entry's `after`. In memory nothing changes, and files
    // written before this (full states everywhere) read the same way.
    private enum CodingKeys: String, CodingKey { case formatVersion, catalog, state, history }
    private struct StoredState: Codable {
        /// The state, with `units` holding only the changed characters and `quizLog` only the new answers when a
        /// change from the previous state.
        var state: GameState
        var delta: Bool?
        var unitsRemoved: [String]?
        var quizLogKeep: Int?
        private enum Extra: String, CodingKey { case delta, unitsRemoved, quizLogKeep }
        init(_ full: GameState, previous: GameState?) {
            state = full
            guard let previous else { return }
            delta = true
            state.units = full.units.filter { previous.units[$0.key] != $0.value }
            let removed = previous.units.keys.filter { full.units[$0] == nil }.sorted()
            unitsRemoved = removed.isEmpty ? nil : removed
            if let log = full.quizLog, let old = previous.quizLog {
                var keep = 0
                while keep < min(log.count, old.count), log[keep] == old[keep] { keep += 1 }
                if keep == old.count || keep > 0 { quizLogKeep = keep; state.quizLog = Array(log[keep...]) }
            }
        }
        init(from decoder: Decoder) throws {
            state = try GameState(from: decoder)
            let c = try decoder.container(keyedBy: Extra.self)
            delta = try c.decodeIfPresent(Bool.self, forKey: .delta)
            unitsRemoved = try c.decodeIfPresent([String].self, forKey: .unitsRemoved)
            quizLogKeep = try c.decodeIfPresent(Int.self, forKey: .quizLogKeep)
        }
        func encode(to encoder: Encoder) throws {
            try state.encode(to: encoder)
            var c = encoder.container(keyedBy: Extra.self)
            try c.encodeIfPresent(delta, forKey: .delta)
            try c.encodeIfPresent(unitsRemoved, forKey: .unitsRemoved)
            try c.encodeIfPresent(quizLogKeep, forKey: .quizLogKeep)
        }
        func resolved(previous: GameState?) throws -> GameState {
            guard delta == true else { return state }
            guard let previous else { throw GameError("操作历史缺少起始状态。") }
            var s = state
            var units = previous.units
            for key in unitsRemoved ?? [] { units[key] = nil }
            for (key, unit) in state.units { units[key] = unit }
            s.units = units
            if let keep = quizLogKeep {
                guard let old = previous.quizLog, keep <= old.count else { throw GameError("操作历史的作答记录无效。") }
                s.quizLog = Array(old.prefix(keep)) + (state.quizLog ?? [])
            }
            return s
        }
    }
    private struct StoredReceipt: Codable {
        var id: String
        var sequence: Int
        var command: GameCommand
        var dice: [DiceResult]
        var events: [GameEvent]
        var before: StoredState?
        var after: StoredState
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        formatVersion = try c.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
        catalog = try c.decode(GameCatalog.self, forKey: .catalog)
        state = try c.decode(GameState.self, forKey: .state)
        let stored = try c.decode([StoredReceipt].self, forKey: .history)
        var receipts: [OperationReceipt] = []
        receipts.reserveCapacity(stored.count)
        for entry in stored {
            let previous = receipts.last?.after
            guard let before = try entry.before?.resolved(previous: previous) ?? previous else { throw GameError("操作历史缺少起始状态。") }
            let after = try entry.after.resolved(previous: before)
            receipts.append(OperationReceipt(id: entry.id, sequence: entry.sequence, command: entry.command, dice: entry.dice,
                                             events: entry.events, before: before, after: after))
        }
        history = receipts
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(formatVersion, forKey: .formatVersion)
        try c.encode(catalog, forKey: .catalog)
        try c.encode(state, forKey: .state)
        var previous: GameState?
        let stored = history.map { r -> StoredReceipt in
            let before: StoredState? = previous == r.before ? nil : StoredState(r.before, previous: previous)
            defer { previous = r.after }
            return StoredReceipt(id: r.id, sequence: r.sequence, command: r.command, dice: r.dice, events: r.events,
                                 before: before, after: StoredState(r.after, previous: r.before))
        }
        try c.encode(stored, forKey: .history)
    }
    public func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
    public static func decoded(_ bytes: Data, pauseOnRestore: Bool = true) throws -> GameArchive {
        var archive = try JSONDecoder().decode(GameArchive.self, from: bytes)
        try archive.validate()
        if pauseOnRestore { archive.state.pauseReasons.insert(.manual) }
        return archive
    }
}

public final class AtomicGameStore {
    public let url: URL
    public init(url: URL) { self.url = url }
    public func save(_ archive: GameArchive) throws {
        let data = try archive.encoded()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
    public func load() throws -> GameArchive { try GameArchive.decoded(Data(contentsOf: url)) }
}
