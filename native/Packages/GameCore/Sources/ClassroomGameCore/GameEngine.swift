import Foundation

public final class GameEngine {
    public let catalog: GameCatalog
    public private(set) var state: GameState
    public private(set) var history: [OperationReceipt]
    private let persist: ((GameArchive) throws -> Void)?

    public init(catalog: GameCatalog, state: GameState, history: [OperationReceipt] = [],
                persist: ((GameArchive) throws -> Void)? = nil) throws {
        let archive = GameArchive(catalog: catalog, state: state, history: history)
        try archive.validate()
        self.catalog = catalog; self.state = state; self.history = history; self.persist = persist
    }
    public var archive: GameArchive { GameArchive(catalog: catalog, state: state, history: history) }

    @discardableResult
    public func apply(_ command: GameCommand, id: String = UUID().uuidString) throws -> OperationReceipt {
        guard !id.isEmpty else { throw GameError("操作ID不能为空。") }
        if let recorded = history.first(where: { $0.id == id }) {
            guard recorded.command == command else { throw GameError("同一操作ID对应了不同请求。") }
            return recorded // Retries/read-only replays never roll or pay rewards again.
        }
        var evaluation = Evaluation(state: state, catalog: catalog)
        try evaluation.execute(command)
        try evaluation.state.validate(catalog: catalog)
        let receipt = OperationReceipt(id: id, sequence: history.count + 1, command: command,
                                       dice: evaluation.dice, events: evaluation.events,
                                       before: state, after: evaluation.state)
        let nextHistory = history + [receipt]
        try persist?(GameArchive(catalog: catalog, state: evaluation.state, history: nextHistory))
        state = evaluation.state; history = nextHistory
        return receipt
    }
    public func replay(_ id: String) throws -> OperationReceipt {
        guard let entry = history.first(where: { $0.id == id }) else { throw GameError("操作记录不存在。") }
        return entry
    }
    @discardableResult
    public func undo() throws -> OperationReceipt {try restoreLastOperation(preservingPresentation:false)}
    /// Teacher resource undo must not restore an obsolete book/editor pause
    /// after the user has changed presentation surfaces.
    @discardableResult
    public func undoPreservingPresentationPause()throws->OperationReceipt {try restoreLastOperation(preservingPresentation:true)}
    private func restoreLastOperation(preservingPresentation:Bool)throws->OperationReceipt {
        guard let entry=history.last else{throw GameError("没有可撤销的游戏操作。")}
        let shortened=Array(history.dropLast());var restored=entry.before
        if preservingPresentation {
            let metadata:Set<GamePause>=[.manual,.book,.editor,.history,.background]
            restored.pauseReasons.subtract(metadata);restored.pauseReasons.formUnion(state.pauseReasons.intersection(metadata))
            if state.battle?.current==restored.battle?.current && state.battle?.round==restored.battle?.round {restored.remainingSeconds=state.remainingSeconds}
        }
        try persist?(GameArchive(catalog:catalog,state:restored,history:shortened))
        state=restored;history=shortened;return entry
    }
    public func rollback(after id: String) throws {
        guard let index = history.firstIndex(where: { $0.id == id }) else { throw GameError("历史操作不存在。") }
        let shortened = Array(history.prefix(index + 1)), restored = history[index].after
        try persist?(GameArchive(catalog: catalog, state: restored, history: shortened))
        state = restored; history = shortened
    }
    public func setPause(_ reason: GamePause, enabled: Bool) throws {
        // View changes are metadata, not game actions. Pausing remains effective if saving fails.
        if enabled {
            state.pauseReasons.insert(reason)
            try persist?(archive)
        } else {
            var next = state; next.pauseReasons.remove(reason)
            try persist?(GameArchive(catalog: catalog, state: next, history: history))
            state = next
        }
    }
    public func extendTime(by seconds: Double) throws {
        guard seconds.isFinite, seconds > 0, (state.remainingSeconds + seconds).isFinite else { throw GameError("延长时间无效。") }
        var next = state; next.remainingSeconds += seconds
        try persist?(GameArchive(catalog: catalog, state: next, history: history)); state = next
    }
    @discardableResult
    public func advanceClock(by seconds: Double) throws -> OperationReceipt? {
        guard seconds.isFinite, seconds >= 0 else { throw GameError("计时时长无效。") }
        guard state.pauseReasons.isEmpty, let current = state.battle?.current,
              state.units[current]?.kind == .player, seconds > 0 else { return nil }
        if seconds >= state.remainingSeconds { return try apply(.endTurn(actor: current, timedOut: true)) }
        state.remainingSeconds -= seconds
        return nil
    }
}

struct Evaluation {
    var state: GameState
    let catalog: GameCatalog
    var dice: [DiceResult] = []
    var events: [GameEvent] = []

    func unit(_ id: String) throws -> GameUnit {
        guard let value = state.units[id] else { throw GameError("角色或怪物不存在：\(id)") }; return value
    }
    func acting(_ id: String) throws -> GameUnit {
        let value = try unit(id)
        guard value.isAlive else { throw GameError("倒地或战败单位不能行动。") }
        guard state.phase == .exploration || state.isBattle else { throw GameError("当前阶段不能正常行动。") }
        if let battle = state.battle {
            guard battle.current == id, !battle.acted.contains(id), value.canActFromRound <= battle.round else { throw GameError("尚未轮到该角色行动。") }
        } else if value.kind != .player { throw GameError("探索阶段不执行怪物回合。") }
        return value
    }
    func inRange(_ from: GameUnit, node: Int, range: Int) throws {
        guard let distance = state.map.distance(from: from.nodeID, to: node), distance <= range else { throw GameError("目标不在合法射程内。") }
    }
    mutating func roll(_ formula: DiceFormula, source: String) throws -> DiceResult {
        try formula.validate()
        var values: [Int] = []
        for _ in 0..<formula.count {
            if source == "damage", formula.sides == 20, let forced = state.random.damageD20Override {
                guard (1...20).contains(forced) else { throw GameError("验证D20值必须在1…20。") }
                values.append(forced); state.random.damageD20Override = nil
                events.append(GameEvent("verificationRoll", amount: forced, detail: "伤害D20"))
            } else { values.append(try state.random.next(upperBound: formula.sides)) }
        }
        let total = try values.reduce(formula.flat) { try checkedAdd($0, $1) }
        let result = DiceResult(source: source, formula: formula, values: values, total: total,
                                naturalTwenty: source == "damage" && formula.sides == 20 && values.contains(20))
        dice.append(result); return result
    }
    mutating func spend(_ id: String, cost: Int) throws {
        var actor = try unit(id)
        guard cost >= 0, actor.ap >= cost else { throw GameError("行动点不足。") }
        actor.ap -= cost; state.units[id] = actor
        events.append(GameEvent("ap", actor: id, target: id, amount: -cost))
    }

    mutating func execute(_ command: GameCommand) throws {
        switch command {
        case .configureCampaignSite(let node,let config):try configureCampaignSite(node:node,configuration:config)
        case .tradeCampaignSite(let actor,let item,let buy):try tradeCampaignSite(actor:actor,item:item,buy:buy)
        case .resolveCampaignSite(let actor,let accept):try resolveCampaignSite(actor:actor,accept:accept)
        case .campaignMove(let actors,let node):
            let travelers=try campaignTravelers(actors)
            guard travelers.allSatisfy({(state.map.neighbors($0.nodeID).contains(node) || $0.nodeID==node)}) else{throw GameError("道路不连续。")}
            for id in actors {state.units[id]?.nodeID=node}
            state.map.revealed.insert(node)
            events.append(GameEvent("campaignArrival",actor:actors.first,detail:String(node)))
        case .interactCampaignNode(let actors):
            let travelers=try campaignTravelers(actors),nodeID=travelers[0].nodeID
            guard let index=state.map.nodes.firstIndex(where:{$0.id==nodeID}) else{throw GameError("地点不存在。")}
            let node=state.map.nodes[index]
            if node.kind == .reward,let reward=node.reward,!node.rewardCompleted {
                try rewardActors(actors,reward:ResourceReward(coins:reward.coins,score:reward.score,items:reward.items),source:"nodeReward")
                state.map.nodes[index].rewardCompleted=true
            }else if node.kind == .combat || node.kind == .boss {
                let enemies=state.units.values.filter{$0.kind == .monster && $0.isAlive && $0.nodeID==nodeID}.map(\.id).sorted()
                guard !enemies.isEmpty else{throw GameError("此地点的敌人已清理。")}
                for id in state.players.filter(\.isAlive).map(\.id) {
                    var player=try unit(id);player.ap=try GameRules.attributes(player,catalog:catalog).baseAP;state.units[id]=player
                }
                // Only the team that came here fights (its members at this spot); another team standing nearby or
                // on the same spot is not pulled into this battle.
                let teams=Set(travelers.map{$0.teamID ?? $0.id})
                let heroes=state.players.filter{teams.contains($0.teamID ?? $0.id) && $0.nodeID==nodeID}.map(\.id)
                try start(kind:.pve,monsters:enemies,heroes:heroes.isEmpty ? travelers.map(\.id):heroes)
            }else{throw GameError(node.kind == .reward ? "此处补给已领取。":"此地点没有待处理事件。")}
            events.append(GameEvent("campaignInteraction",actor:actors.first,detail:String(nodeID)))
        case .refillCampaignMovement(let actors,let coins,let manual):
            guard state.phase == .exploration,state.battle==nil,!actors.isEmpty,Set(actors).count==actors.count,coins>=0,!manual || coins==0 else{throw GameError("无法补充移动条。")}
            var total=0
            for id in actors {let actor=try unit(id);guard actor.kind == .player else{throw GameError("请选择队伍成员。")};total=try checkedAdd(total,actor.coins)}
            guard total>=coins else{throw GameError("全队金币不足。")}
            var unpaid=coins
            for id in actors.sorted(){let payment=min(unpaid,state.units[id]!.coins);state.units[id]!.coins-=payment;unpaid-=payment}
            events.append(GameEvent("campaignMovementRefilled",amount:coins,detail:manual ? "manual":"coins"))
        case .monsterStep: try monsterStep()
        case .editPlayer(let id,let value):try editPlayer(id,value:value)
        case .grantPlayerResources(let ids,let ap,let coins):try grantPlayerResources(ids,ap:ap,coins:coins)
        case .grantPlayerSupplies(let ids,let movement,let coins):try grantPlayerSupplies(ids,movement:movement,coins:coins)
        case .grantPlayerRewards(let ids,let movement,let coins,let score):try grantPlayerSupplies(ids,movement:movement,coins:coins,score:score)
        case .givePlayerResource(let from,let to,let coins,let item,let count):try givePlayerResource(from:from,to:to,coins:coins,item:item,count:count)
        case .startCampaignDuel(let node,let teams):try startDuel(node:node,teams:teams)
        case .resetDuelLimits:state.pvpPairs=nil;events.append(GameEvent("duelLimitsReset"))
        case .editResources(let id, let patch):
            if let health = patch.health { try setHealth(id, value: health, killer: nil) }
            var edited = try unit(id)
            if let shield = patch.shield { edited.shield = shield }
            if let ap = patch.ap { edited.ap = ap }
            if let coins = patch.coins { edited.coins = coins }
            if let score = patch.score { edited.score = score }
            state.units[id] = edited
            events.append(GameEvent("teacherResources", target: id))
        case .startBattle(let kind, let monsters): try start(kind: kind, monsters: monsters)
        case .move(let actors, let path): try move(actors: actors, path: path)
        case .attack(let actor, let target): try attack(actor: actor, target: target)
        case .cast(let actor, let skill, let target): try cast(actor: actor, skillID: skill, target: target)
        case .useItem(let actor, let item, let target): try useItem(actor: actor, itemID: item, target: target)
        case .rescue(let actor, let target): try rescue(actor: actor, target: target)
        case .endTurn(let actor, let timeout):
            _ = try acting(actor)
            guard state.battle != nil else { throw GameError("探索阶段没有自动行动队列。") }
            if timeout { state.units[actor]?.ap = 0; events.append(GameEvent("timeout", actor: actor)) }
            state.battle?.acted.insert(actor); state.battle?.current = nil
        case .joinMonster(let id): try join(id)
        case .reward(let actors, let reward): try rewardActors(actors, reward: reward)
        case .setHealth(let id, let value, let killer): try setHealth(id, value: value, killer: killer)
        case .revive(let id): try revive(id)
        case .equip(let id, let slot, let item): try equip(id, slot: slot, itemID: item)
        case .configureTeams(let names,let members):try configureTeams(names:names,members:members)
        case .mergeTeams(let source,let destination):try mergeTeams(source:source,destination:destination)
        case .transferTeamResource(let from,let to,let coins,let item,let count):try transferTeamResource(from:from,to:to,coins:coins,item:item,count:count)
        case .teacherTransferTeamResource(let from,let to,let coins,let item,let count):try transferTeamResource(from:from,to:to,coins:coins,item:item,count:count,teacher:true)
        case .applyPlayerProfile(let id,let name,let appearance):
            let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
            guard state.units[id]?.kind == .player,!clean.isEmpty,clean.count<=40 else{throw GameError("人物姓名需为1至40个字符。")}
            try appearance.validate();state.units[id]?.name=clean;state.units[id]?.appearance=appearance
            events.append(GameEvent("playerProfile",target:id,detail:clean))
        case .addHost(let id,let name,let classID,let team,let node,let appearance):
            guard state.phase == .exploration,state.battle==nil,!state.players.contains(where:{$0.host}),state.players.filter({!$0.host}).count<=6,state.units[id]==nil,state.teams.contains(where:{$0.id==team}),state.map.nodes.contains(where:{$0.id==node}) else{throw GameError("主持人只能在探索时加入，且最多一名。")}
            state.units[id]=try GameFactory.player(id:id,name:name,classID:classID,teamID:team,nodeID:node,host:true,catalog:catalog)
            try appearance?.validate();state.units[id]?.appearance=appearance
            events.append(GameEvent("hostJoined",actor:id))
        case .playerEnter(let id,let name,let classID,let team,let node,let appearance,let loadout):
            try enter(id:id,name:name,classID:classID,team:team,node:node,appearance:appearance,loadout:loadout)
        case .playerLeave(let id):try leave(id)
        case .movePlayerToTeam(let id, let team):
            guard state.phase == .exploration, state.battle == nil else { throw GameError("请先结束战斗再换队。") }
            guard try unit(id).kind == .player, state.teams.contains(where: { $0.id == team }) else { throw GameError("换队对象或队伍无效。") }
            guard state.units[id]?.teamID != team else { throw GameError("已经在这个队伍里。") }
            // Join the new team where it stands (its first member still standing, else any member); an empty team: stay put.
            let mates = state.players.filter { $0.id != id && $0.teamID == team }
            if let spot = (mates.first(where: \.isAlive) ?? mates.first)?.nodeID { state.units[id]?.nodeID = spot }
            state.units[id]?.teamID = team
            events.append(GameEvent("team", target: id, detail: team))
        case .removePlayer(let id):
            guard state.phase == .exploration, state.battle == nil else { throw GameError("请先结束战斗再删除玩家。") }
            let removed = try unit(id)
            guard removed.kind == .player else { throw GameError("只能删除玩家。") }
            guard removed.host || state.players.filter({ !$0.host && $0.id != id }).count >= 1 else { throw GameError("至少要保留一名学生。") }
            state.units.removeValue(forKey: id)
            events.append(GameEvent("playerRemoved", target: id, detail: removed.name))
        case .changeTeam(let id, let team):
            guard try unit(id).kind == .player, state.teams.contains(where: { $0.id == team }) else { throw GameError("换队对象或队伍无效。") }
            state.units[id]?.teamID = team; events.append(GameEvent("team", target: id, detail: team))
        case .reorderQueue(let queue):
            guard let battle = state.battle, Set(queue) == Set(battle.queue), queue.count == battle.queue.count else { throw GameError("改队列必须保留所有参战单位各一次。") }
            state.battle?.queue = queue
        case .finishBattle(let winner, let byScore):
            guard let battle = state.battle else { throw GameError("当前没有战斗。") }
            if battle.kind != .pve && battle.duel != true && winner == nil && !byScore { throw GameError("提前结束PVP须指定胜者或按积分结算。") }
            if let winner {
                guard battle.queue.contains(where: { state.units[$0].map { GameRules.faction($0, in: state) == winner } ?? false }) else { throw GameError("指定胜者不属于参战阵营。") }
            }
            try finish(winner: winner, byScore: byScore)
        case .refillExploration:
            guard state.phase == .exploration else { throw GameError("只在探索时手动补足行动点。") }
            for id in state.players.map(\.id) { var actor = try unit(id); try GameRules.refill(&actor, catalog: catalog); state.units[id] = actor }
        case .configureNodeEncounter(let id, let templates): try configureNodeEncounter(id, templates: templates)
        case .configureNodeReward(let id, let reward): try configureNodeReward(id, reward: reward)
        case .resetNodeReward(let id): try resetNodeReward(id)
        case .setDifficulty(let level): try setDifficulty(level)
        case .setMonsterDrops(let id, let student, let drops): try setMonsterDrops(id, student: student, drops: drops)
        case .refreshNodes(let list, _): try refreshNodes(list)
        case .campaignLottery(let actor, let tier): try campaignLottery(actor: actor, tier: tier)
        case .rewardLottery(let actor, let tier): try campaignLottery(actor: actor, tier: tier, free: true)
        case .customWheel(let actor, let wheel): try customWheel(actor: actor, wheel: wheel)
        case .answerCampaignQuiz(let actor, let correct, let coins): try answerCampaignQuiz(actor: actor, correct: correct, coins: coins)
        case .recordCampaignQuiz(let record): try recordCampaignQuiz(record)
        case .editQuizRecord(let index, let picks, let correct): try editQuizRecord(index: index, picks: picks, correct: correct)
        case .removeQuizRecord(let index): try removeQuizRecord(index: index)
        case .retreatAfterDefeat:
            guard let battle = state.battle, battle.kind == .pve, !state.players.contains(where: { $0.isAlive && battle.queue.contains($0.id) }) else { throw GameError("只有全队倒地时才能撤回地图。") }
            try finish(winner: "monsters", byScore: false)
            for player in state.players where battle.queue.contains(player.id) {
                var unit = player; unit.health = 1; unit.shield = 0; unit.damageBuff = nil; unit.canActFromRound = 1
                state.units[unit.id] = unit
            }
            events.append(GameEvent("retreat", detail: "全队倒地，撤回地图"))
        }
        try checkOutcome()
        if let current = state.battle?.current, let actor = state.units[current], !actor.isAlive || actor.ap == 0 {
            state.battle?.acted.insert(current); state.battle?.current = nil
        }
        if state.battle != nil && state.battle?.current == nil &&
            !state.pauseReasons.contains(.allPlayersDown) && !state.pauseReasons.contains(.noSurvivors) { try nextActor() }
    }

    func campaignTravelers(_ actors:[String])throws->[GameUnit] {
        guard state.phase == .exploration,state.battle==nil,!actors.isEmpty,Set(actors).count==actors.count else{throw GameError("请先结束当前战斗。")}
        let travelers=try actors.map{try unit($0)}
        guard travelers.allSatisfy({$0.kind == .player && $0.isAlive && $0.nodeID==travelers[0].nodeID}) else{throw GameError("同行成员必须存活且位于同一地点。")}
        return travelers
    }
    mutating func configureNodeEncounter(_ id:Int,templates:[String])throws {
        guard state.phase == .exploration,state.battle == nil,
              let index=state.map.nodes.firstIndex(where:{$0.id==id}),
              (state.map.nodes[index].kind == .combat || state.map.nodes[index].kind == .boss) else {throw GameError("只能在行程暂停时编辑战斗或首领地点。")}
        guard !templates.isEmpty,templates.count<=3,(state.map.nodes[index].kind != .boss || templates.count==1) else {throw GameError("普通战斗需配置1—3只怪物；首领地点固定1只。")}
        for template in templates {_ = try catalog.monster(template)}
        let old=state.units.values.filter{$0.kind == .monster && $0.nodeID==id}.map(\.id)
        for monster in old {state.units.removeValue(forKey:monster)}
        for (offset,template) in templates.enumerated() {
            let monster=try scaledMonster(GameFactory.monster(id:"m-\(id)-\(offset+1)",templateID:template,nodeID:id,catalog:catalog))
            state.units[monster.id]=monster
        }
        events.append(GameEvent("nodeEncounterConfigured",amount:templates.count,detail:"node=\(id);templates=\(templates.joined(separator:","))"))
    }

    mutating func configureNodeReward(_ id:Int,reward:NodeReward)throws {
        guard state.phase == .exploration,state.battle == nil,
              let index=state.map.nodes.firstIndex(where:{$0.id==id}),state.map.nodes[index].kind == .reward else {
            throw GameError("只能在行程暂停时编辑补给地点。")
        }
        guard reward.coins>=0,reward.score>=0,reward.coins<=100_000,reward.score<=100_000,reward.items.count<=16,
              reward.items.values.allSatisfy({$0>0 && $0<=1_000}) else {throw GameError("奖励数量无效，请输入非负整数。")}
        for item in reward.items.keys {_ = try catalog.item(item)}
        state.map.nodes[index].reward=reward
        events.append(GameEvent("nodeRewardConfigured",amount:reward.coins,detail:"node=\(id);score=\(reward.score);claimed=\(state.map.nodes[index].rewardCompleted)"))
    }
    mutating func resetNodeReward(_ id:Int)throws {
        guard state.phase == .exploration,state.battle == nil,
              let index=state.map.nodes.firstIndex(where:{$0.id==id}),state.map.nodes[index].kind == .reward,
              state.map.nodes[index].rewardCompleted else {throw GameError("只能在探索暂停时重置已领取的补给地点。")}
        state.map.nodes[index].rewardCompleted=false
        events.append(GameEvent("nodeRewardReset",detail:"node=\(id);explicit=true"))
    }

    /// `heroes`: who fights a PVE battle (the team that arrived); nil = the teams with someone where the monsters are.
    mutating func start(kind: BattleKind, monsters: [String], heroes: [String]? = nil) throws {
        guard state.phase == .exploration, state.battle == nil else { throw GameError("新战斗应从探索阶段开始。") }
        let playerIDs = state.players.map(\.id)
        var participants = playerIDs
        if kind == .pve {
            guard !monsters.isEmpty, Set(monsters).count == monsters.count else { throw GameError("PVE需要有效的敌人列表。") }
            for id in monsters { let enemy = try unit(id); guard enemy.kind == .monster && enemy.isAlive else { throw GameError("战败怪物不能自动重新加入。") } }
            // Split teams fight their own encounters: only the teams with someone standing where the monsters are
            // join (the whole team, as before). With one team, or nobody there, everyone joins as always.
            let fields = Set(try monsters.map { try unit($0).nodeID })
            let teams = Set(state.players.filter { fields.contains($0.nodeID) }.map { $0.teamID ?? "" })
            if let heroes, !heroes.isEmpty { participants = state.players.map(\.id).filter(heroes.contains) }
            else if !teams.isEmpty { participants = state.players.filter { teams.contains($0.teamID ?? "") }.map(\.id) }
            // Lock unified participant-count + difficulty scaling once when entering PVE combat.
            let activeFighters = PartyScaling.clampedParticipants(max(1, participants.filter { state.units[$0]?.isAlive == true }.count))
            let difficulty = state.effectiveDifficulty
            let enemyCount = monsters.count
            for id in monsters {
                var enemy = try unit(id)
                let def = try catalog.monster(enemy.templateID)
                let oldMax = max(1, try GameRules.attributes(enemy, catalog: catalog).maximumHealth)
                let scaledAttrs = difficulty.monsterAttributes(def.attributes, participants: activeFighters, enemyCount: enemyCount)
                let newMax = max(1, scaledAttrs.maximumHealth)
                enemy.baseAttributes = scaledAttrs
                if enemy.health >= oldMax {
                    enemy.health = newMax
                } else {
                    enemy.health = min(newMax, max(1, (enemy.health * newMax + oldMax / 2) / oldMax))
                }
                if enemy.shield > 0 {
                    let targetShield = difficulty.scaledShield(def.shield, participants: activeFighters)
                    let baseMapShield = max(1, difficulty.scaledShield(def.shield, participants: 2))
                    if enemy.health >= newMax && (enemy.shield == baseMapShield || enemy.shield == def.shield) {
                        enemy.shield = targetShield
                    } else {
                        enemy.shield = min(targetShield, max(1, (enemy.shield * targetShield + baseMapShield / 2) / baseMapShield))
                    }
                }
                state.units[id] = enemy
            }
            participants += monsters
        } else {
            guard monsters.isEmpty else { throw GameError("PVP不加入怪物。") }
            let alive = state.players.filter(\.isAlive)
            let factions = Set(alive.map { kind == .freeForAll ? $0.id : $0.teamID ?? $0.id })
            guard factions.count >= 2 else { throw GameError("PVP至少需要两个存活阵营。") }
        }
        var initiatives: [Initiative] = []
        for id in participants { initiatives.append(Initiative(unitID: id, value: try roll(DiceFormula(sides: 20), source: "initiative").total)) }
        let queue = try orderedInitiatives(initiatives)
        for id in participants {
            var actor = try unit(id); actor.active = true; actor.canActFromRound = 1; actor.skillUses = [:]
            try GameRules.refill(&actor, catalog: catalog); state.units[id] = actor
            if actor.kind == .monster { state.map.revealed.insert(actor.nodeID) }
        }
        state.phase = kind == .pve ? .pve : kind == .teamPvp ? .teamPvp : .freeForAll
        state.battle = BattleState(kind: kind, queue: queue, initiatives: initiatives)
        state.lastOutcome = nil; state.remainingSeconds = catalog.rules.decisionSeconds
        state.pauseReasons.remove(.allPlayersDown); state.pauseReasons.remove(.noSurvivors)
        events.append(GameEvent("battleStarted", detail: kind.rawValue))
    }
    static func duelKey(_ teams:[String])->String {teams.sorted().joined(separator:"|")}
    mutating func startDuel(node:Int,teams:[String])throws {
        guard state.phase == .exploration,state.battle==nil else{throw GameError("请先结束当前战斗。")}
        guard teams.count==2,Set(teams).count==2 else{throw GameError("PVP需要两支不同的队伍。")}
        let key=Self.duelKey(teams)
        guard !(state.pvpPairs ?? []).contains(key) else{throw GameError("这两队已经进行过PVP，可由GM重置次数。")}
        let fighters=state.players.filter{$0.isAlive && $0.nodeID==node && teams.contains($0.teamID ?? "")}
        guard teams.allSatisfy({t in fighters.contains{$0.teamID==t}}) else{throw GameError("两队都要有存活成员在同一地点。")}
        var initiatives:[Initiative]=[]
        for u in fighters { initiatives.append(Initiative(unitID:u.id,value:try roll(DiceFormula(sides:20),source:"initiative").total)) }
        let queue=try orderedInitiatives(initiatives)
        for u in fighters {
            var actor=try unit(u.id);actor.active=true;actor.canActFromRound=1;actor.skillUses=[:]
            try GameRules.refill(&actor,catalog:catalog);state.units[u.id]=actor
        }
        var battle=BattleState(kind:.teamPvp,queue:queue,initiatives:initiatives);battle.duel=true
        state.phase = .teamPvp;state.battle=battle
        state.lastOutcome=nil;state.remainingSeconds=catalog.rules.decisionSeconds
        state.pauseReasons.remove(.allPlayersDown);state.pauseReasons.remove(.noSurvivors)
        state.pvpPairs=(state.pvpPairs ?? [])+[key]
        events.append(GameEvent("battleStarted",detail:"duel:"+key))
    }
    /// Duel spoils: the winners take 30% of each loser's coins and score, plus one random item from the losers' packs.
    /// Everybody who fell gets back up with 1 health, as after a wipe in the wild.
    mutating func settleDuel(_ battle:BattleState,winner:String?)throws {
        let fighters=battle.queue.compactMap{state.units[$0]}.filter{$0.kind == .player}
        if let winner {
            let winners=fighters.filter{$0.teamID==winner}.map(\.id).sorted(),losers=fighters.filter{$0.teamID != winner}.map(\.id).sorted()
            if !winners.isEmpty {
                var coins=0,score=0
                for id in losers {
                    let c=(state.units[id]!.coins*30)/100,s=(state.units[id]!.score*30)/100
                    state.units[id]!.coins-=c;state.units[id]!.score-=s;coins+=c;score+=s
                }
                for (i,id) in winners.enumerated() {
                    state.units[id]!.coins=try checkedAdd(state.units[id]!.coins,coins/winners.count+(i<coins%winners.count ? 1:0))
                    state.units[id]!.score=try checkedAdd(state.units[id]!.score,score/winners.count+(i<score%winners.count ? 1:0))
                }
                var pool:[(String,String)]=[]
                for id in losers { for (item,n) in state.units[id]!.inventory.sorted(by:{$0.key<$1.key}) where n>0 { pool+=Array(repeating:(id,item),count:n) } }
                var taken="无"
                if !pool.isEmpty {
                    let (from,item)=pool[try state.random.next(upperBound:pool.count)-1]
                    let to=winners[try state.random.next(upperBound:winners.count)-1]
                    let left=(state.units[from]!.inventory[item] ?? 0)-1
                    if left>0 {state.units[from]!.inventory[item]=left}else{state.units[from]!.inventory.removeValue(forKey:item)}
                    state.units[to]!.inventory[item]=try checkedAdd(state.units[to]!.inventory[item] ?? 0,1)
                    taken=item
                }
                events.append(GameEvent("duelSpoils",target:winner,amount:coins,detail:"score=\(score);item=\(taken)"))
            }
        }
        for u in fighters where !u.isAlive { state.units[u.id]!.health=1 }
    }
    mutating func orderedInitiatives(_ entries: [Initiative]) throws -> [String] {
        var ordered: [String] = []
        for value in Set(entries.map(\.value)).sorted(by: >) {
            var group = entries.filter { $0.value == value }.map(\.unitID).sorted()
            if group.count > 1 {
                for index in stride(from: group.count - 1, through: 1, by: -1) {
                    let selected = try state.random.next(upperBound: index + 1) - 1
                    group.swapAt(index, selected)
                    events.append(GameEvent("initiativeTie", amount: selected, detail: "\(index + 1)"))
                }
            }
            ordered += group
        }
        return ordered
    }
    /// Someone comes on (see `GameCommand.playerEnter`).
    mutating func enter(id:String,name:String,classID:String,team:String,node:Int,appearance:PlayerAppearance?,loadout:Equipment) throws {
        let host=id=="p7"
        guard host || (1...6).map({"p\($0)"}).contains(id) else{throw GameError("座位无效：\(id)")}
        guard state.units[id]==nil else{throw GameError(host ? "老师已经在场上。":"这个座位已经有人。")}
        guard host ? !state.players.contains(where:{$0.host}):state.players.filter({!$0.host}).count<6 else{throw GameError(host ? "老师已经在场上。":"学生最多6名。")}
        guard state.teams.contains(where:{$0.id==team}) else{throw GameError("没有这支队伍。")}
        guard state.phase == .exploration || state.isBattle else{throw GameError("现在不能出场。")}
        let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty,clean.count<=40 else{throw GameError("姓名需为1至40个字符。")}
        var spot=node
        if let battle=state.battle {
            let fighters=battle.queue.compactMap{state.units[$0]}
            if battle.kind == .pve {
                guard let enemy=fighters.first(where:{$0.kind == .monster}) else{throw GameError("这场战斗没有怪物。")}
                spot=enemy.nodeID
            } else {
                guard let mate=fighters.first(where:{$0.kind == .player && $0.teamID==team}) else{throw GameError("只能加入正在对战的一方。")}
                spot=mate.nodeID
            }
        }
        guard state.map.nodes.contains(where:{$0.id==spot}) else{throw GameError("出场地点无效。")}
        var hero=try GameFactory.player(id:id,name:clean,classID:classID,teamID:team,nodeID:spot,host:host,catalog:catalog)
        try appearance?.validate();hero.appearance=appearance
        for slot in ItemSlot.allCases {
            guard let item=loadout[slot] else{continue}
            let definition=try catalog.item(item)
            guard definition.kind == .equipment,definition.slot == slot else{throw GameError("装备放错了槽位：\(definition.name)")}
        }
        hero.equipment=Equipment(weapon:loadout.weapon ?? hero.equipment.weapon,armor:loadout.armor,accessory:loadout.accessory)
        let stats=try GameRules.attributes(hero,catalog:catalog)
        hero.health=stats.maximumHealth;hero.ap=stats.maximumAP
        guard var battle=state.battle else{
            state.units[id]=hero;events.append(GameEvent(host ? "hostJoined":"playerJoined",actor:id));return
        }
        // Into the running battle: ordered by its own initiative, allowed to act from this very round.
        hero.active=true;hero.canActFromRound=battle.round;hero.skillUses=[:]
        state.units[id]=hero
        let entry=Initiative(unitID:id,value:try roll(DiceFormula(sides:20),source:"initiative").total)
        var values:[String:Int]=[:];for i in battle.initiatives {values[i.unitID]=i.value}
        let at=battle.queue.firstIndex(where:{(values[$0] ?? 0)<entry.value}) ?? battle.queue.count
        battle.queue.insert(id,at:at);battle.initiatives.append(entry);state.battle=battle
        state.pauseReasons.remove(.allPlayersDown)
        if state.battle?.current==nil {try nextActor()}
        events.append(GameEvent(host ? "hostJoined":"playerJoined",actor:id,detail:"battle"))
    }
    /// Someone leaves (see `GameCommand.playerLeave`).
    mutating func leave(_ id:String) throws {
        let gone=try unit(id)
        guard gone.kind == .player else{throw GameError("只能让玩家退场。")}
        guard gone.host || state.players.contains(where:{!$0.host && $0.id != id}) else{throw GameError("至少要保留一名学生。")}
        if var battle=state.battle,battle.queue.contains(id) {
            guard battle.current != id else{throw GameError("正轮到\(gone.shortName)行动，请先结束这个回合再退场。")}
            battle.queue.removeAll{$0==id};battle.initiatives.removeAll{$0.unitID==id};battle.acted.remove(id)
            battle.monsterTargets=battle.monsterTargets?.filter{$0.value != id}
            state.battle=battle
        }
        state.units.removeValue(forKey:id)
        events.append(GameEvent(gone.host ? "hostLeft":"playerRemoved",target:id,detail:gone.name))
        if state.battle != nil {try checkOutcome()}
    }
    mutating func join(_ id: String) throws {
        guard let battle = state.battle, battle.kind == .pve else { throw GameError("仅PVE允许中途加入怪物。") }
        var enemy = try unit(id)
        guard enemy.kind == .monster, enemy.isAlive, !battle.queue.contains(id) else { throw GameError("怪物不可加入或已经参战。") }
        let initiative = try roll(DiceFormula(sides: 20), source: "initiative")
        enemy.active = true; enemy.canActFromRound = try checkedAdd(battle.round, 1); enemy.skillUses = [:]
        try GameRules.refill(&enemy, catalog: catalog); state.units[id] = enemy
        let entry = Initiative(unitID: id, value: initiative.total)
        // Keep existing tie order; randomize the new member's position only within its tie group.
        var queue = battle.queue
        let values = Dictionary(uniqueKeysWithValues: battle.initiatives.map { ($0.unitID, $0.value) })
        let same = queue.indices.filter { values[queue[$0]] == entry.value }
        let insertion: Int
        if let first = same.first { insertion = first + (try state.random.next(upperBound: same.count + 1) - 1) }
        else { insertion = queue.firstIndex(where: { (values[$0] ?? 0) < entry.value }) ?? queue.count }
        queue.insert(id, at: insertion)
        state.battle?.queue = queue; state.battle?.initiatives.append(entry)
        state.map.revealed.insert(enemy.nodeID)
        events.append(GameEvent("monsterJoined", target: id, amount: enemy.canActFromRound))
    }

    mutating func move(actors: [String], path: [Int]) throws {
        let (travelers, stops, triggersEncounters) = try movementPlan(actors: actors, path: path)
        for id in actors { try spend(id, cost: stops.count) }
        for node in stops {
            for id in actors { state.units[id]?.nodeID = node }
            if travelers[0].kind == .player { state.map.revealed.insert(node) }
            if travelers[0].kind == .player, let index = state.map.nodes.firstIndex(where: { $0.id == node }), let reward = state.map.nodes[index].reward,
               !state.map.nodes[index].rewardCompleted {
                try rewardActors(actors, reward: ResourceReward(coins: reward.coins, score: reward.score, items: reward.items), source: "nodeReward")
                state.map.nodes[index].rewardCompleted = true
            }
        }
        let encountered = triggersEncounters ? state.units.values.filter { $0.kind == .monster && $0.isAlive && !$0.active && $0.nodeID == stops.last }.map(\.id).sorted() : []
        if !encountered.isEmpty {
            if state.battle == nil { try start(kind: .pve, monsters: encountered) }
            else { for id in encountered { try join(id) } }
        }
        state.remainingSeconds = catalog.rules.decisionSeconds
        events.append(GameEvent("move", actor: actors.first, amount: stops.count, detail: stops.map(String.init).joined(separator: "→")))
    }

    mutating func attack(actor id: String, target targetID: String) throws {
        let (_, target, attack, stats) = try attackPlan(actor: id, target: targetID)
        if target.kind == .monster && !target.active { try join(targetID) }
        try spend(id, cost: 1)
        let rolled = try roll(attack.dice, source: "damage")
        let amount = max(0, try checkedAdd(rolled.total, stats.damage))
        let down = try damage(targetID, amount: amount, instant: rolled.naturalTwenty, actor: id)
        try rewardDefeats(down ? [targetID] : [], killer: id)
        state.remainingSeconds = catalog.rules.decisionSeconds
    }

    func targets(actor: GameUnit, skill: SkillDefinition, target: ActionTarget?) throws -> [String] {
        switch skill.target {
        case .selfOnly:
            if let target, target != .unit(actor.id) { throw GameError("该技能只能对自己使用。") }
            return [actor.id]
        case .enemy, .ally:
            guard case .unit(let id) = target, let selected = state.units[id], selected.isAlive else { throw GameError("技能需要有效的存活单体目标。") }
            let legal = skill.target == .enemy ? GameRules.enemies(actor, selected, in: state) : actor.id != id && GameRules.allies(actor, selected, in: state)
            guard legal else { throw GameError("技能目标阵营不合法。") }; return [id]
        case .enemiesAtNode, .alliesAtNode:
            guard case .node(let node) = target, state.map.nodes.contains(where: { $0.id == node }) else { throw GameError("技能需要指定一个地图节点。") }
            let selected = state.units.values.filter { unit in
                unit.isAlive && unit.nodeID == node && (skill.target == .enemiesAtNode ? GameRules.enemies(actor, unit, in: state) : GameRules.allies(actor, unit, in: state))
            }.map(\.id).sorted()
            guard !selected.isEmpty else { throw GameError("目标节点没有合法对象。") }; return selected
        }
    }
    mutating func cast(actor id: String, skillID: String, target: ActionTarget?) throws {
        let (actor, skill, selected, stats) = try castPlan(actor: id, skillID: skillID, target: target)
        for targetID in selected where state.units[targetID]?.kind == .monster && state.units[targetID]?.active == false { try join(targetID) }
        try spend(id, cost: skill.cost)
        state.units[id]?.skillUses[skillID, default: 0] += 1
        if actor.kind == .monster && skill.oncePerTurn { state.battle?.onceSkillsThisTurn.insert(skillID) }
        var defeated: [String] = []
        for effect in skill.effects {
            let ids = effect.scope == .caster ? [id] : selected
            if effect.kind == .damage {
                guard let formula = effect.dice else { throw GameError("伤害效果缺少骰子。") }
                let rolled = try roll(formula, source: "damage")
                let amount = max(0, try checkedAdd(rolled.total, effect.amount, stats.damage))
                for targetID in ids { if try damage(targetID, amount: amount, instant: rolled.naturalTwenty, actor: id) { defeated.append(targetID) } }
            } else {
                let rolled = try effect.dice.map { try roll($0, source: effect.kind.rawValue).total } ?? 0
                let amount = max(0, try checkedAdd(effect.amount, rolled))
                for targetID in ids {
                    switch effect.kind {
                    case .heal: try heal(targetID, amount: amount, actor: id)
                    case .shield: try shield(targetID, amount: amount, actor: id)
                    case .damageBuff: try buff(targetID, amount: amount, rounds: effect.rounds, actor: id)
                    case .damage: break
                    }
                }
            }
        }
        try rewardDefeats(Array(Set(defeated)).sorted(), killer: id)
        state.remainingSeconds = catalog.rules.decisionSeconds
        events.append(GameEvent("skill", actor: id, amount: 1, detail: skillID))
    }

    mutating func damage(_ id: String, amount: Int, instant: Bool, actor: String?) throws -> Bool {
        var target = try unit(id)
        guard target.isAlive else { return false }
        let oldHealth = target.health, oldShield = target.shield
        if instant { target.health = 0 }
        else {
            let absorbed = min(target.shield, amount); target.shield -= absorbed
            target.health = max(0, target.health - (amount - absorbed))
        }
        if !target.isAlive { target.shield = 0; target.damageBuff = nil }
        state.units[id] = target
        events.append(GameEvent(instant ? "naturalTwenty" : "damage", actor: actor, target: id, amount: oldHealth - target.health,
                                detail: "护盾减少\(oldShield - target.shield)"))
        return !target.isAlive
    }
    mutating func heal(_ id: String, amount: Int, actor: String?) throws {
        var target = try unit(id); guard target.isAlive else { return }
        let maximum = try GameRules.attributes(target, catalog: catalog).maximumHealth
        let restored = min(amount, maximum - target.health)
        target.health += restored; state.units[id] = target
        events.append(GameEvent("heal", actor: actor, target: id, amount: restored))
    }
    mutating func shield(_ id: String, amount: Int, actor: String?) throws {
        var target = try unit(id); guard target.isAlive else { return }
        let added = max(0, amount - target.shield); target.shield = max(target.shield, amount); state.units[id] = target
        events.append(GameEvent("shield", actor: actor, target: id, amount: added))
    }
    mutating func buff(_ id: String, amount: Int, rounds: Int, actor: String?) throws {
        var target = try unit(id); guard target.isAlive, target.damageBuff.map({ amount >= $0.amount }) ?? true else { return }
        guard rounds > 0 else { throw GameError("增益持续轮数无效。") }
        target.damageBuff = DamageBuff(amount: amount, roundsLeft: rounds, appliedRound: state.battle?.round ?? 0)
        state.units[id] = target; events.append(GameEvent("buff", actor: actor, target: id, amount: amount, detail: "\(rounds)轮"))
    }

    mutating func useItem(actor id: String, itemID: String, target targetID: String) throws {
        let item = try itemPlan(actor: id, itemID: itemID, target: targetID)
        if state.battle != nil { try spend(id, cost: 1) }
        try consume(id, itemID: itemID)
        try heal(targetID, amount: item.heal, actor: id); try shield(targetID, amount: item.shield, actor: id)
        state.remainingSeconds = catalog.rules.decisionSeconds
    }
    mutating func consume(_ id: String, itemID: String) throws {
        var actor = try unit(id)
        guard let count = actor.inventory[itemID], count > 0 else { throw GameError("个人背包缺少所需道具。") }
        if count == 1 { actor.inventory.removeValue(forKey: itemID) } else { actor.inventory[itemID] = count - 1 }
        state.units[id] = actor; events.append(GameEvent("item", actor: id, target: id, amount: -1, detail: itemID))
    }
    mutating func rescue(actor id: String, target targetID: String) throws {
        try rescuePlan(actor: id, target: targetID)
        if state.battle != nil { try spend(id, cost: catalog.rules.rescueCost) }
        try consume(id, itemID: catalog.rules.revivalStone)
        try revive(targetID)
        // Revived on the map away from the team: back on their feet next to the rescuer.
        if state.battle == nil, let at = state.units[id]?.nodeID, state.units[targetID]?.nodeID != at { state.units[targetID]?.nodeID = at }
        try addScore(id, amount: catalog.rules.rescueScore, source: "rescue", target: targetID)
        state.remainingSeconds = catalog.rules.decisionSeconds
    }
    mutating func revive(_ id: String) throws {
        var target = try unit(id)
        guard target.kind == .player, !target.isAlive else { throw GameError("复活目标必须为倒地玩家。") }
        let maximum = try GameRules.attributes(target, catalog: catalog).maximumHealth
        target.health = maximum / 2 + maximum % 2
        target.shield = 0; target.damageBuff = nil
        target.canActFromRound = try state.battle.map { try checkedAdd($0.round, 1) } ?? 1
        state.units[id] = target; events.append(GameEvent("revive", target: id, amount: target.health))
    }
    mutating func setHealth(_ id: String, value: Int, killer: String?) throws {
        var target = try unit(id)
        let maximum = try GameRules.attributes(target, catalog: catalog).maximumHealth
        guard (0...maximum).contains(value) else { throw GameError("当前生命必须在0与最大生命之间。") }
        if let killer { guard try unit(killer).kind == .player else { throw GameError("奖励归属必须为玩家角色。") } }
        let wasAlive = target.isAlive
        target.health = value
        if value == 0 { target.shield = 0; target.damageBuff = nil }
        if !wasAlive && value > 0 { target.canActFromRound = try state.battle.map { try checkedAdd($0.round, 1) } ?? 1 }
        state.units[id] = target
        if value == 0 && (wasAlive || (target.kind == .monster && !target.defeatRewarded)) { try rewardDefeats([id], killer: killer) }
        events.append(GameEvent("teacherHealth", target: id, amount: value))
    }
    mutating func rewardActors(_ ids: [String], reward: ResourceReward, source: String = "teacherReward") throws {
        guard !ids.isEmpty, Set(ids).count == ids.count else { throw GameError("请选择不同的奖励对象。") }
        for (id, count) in reward.items { _ = try catalog.item(id); guard count > 0 else { throw GameError("物品奖励数量必须为正。") } }
        for id in ids {
            var actor = try unit(id)
            guard actor.kind == .player else { throw GameError("课堂奖励对象须为玩家。") }
            let maximum = try GameRules.attributes(actor, catalog: catalog).maximumAP
            let nextAP = try checkedAdd(actor.ap, reward.ap), coins = try checkedAdd(actor.coins, reward.coins)
            guard nextAP >= 0, coins >= 0 else { throw GameError("不能把行动点或金币调整为负数。") }
            let oldAP = actor.ap; actor.ap = min(maximum, nextAP); actor.coins = coins
            actor.score = try checkedAdd(actor.score, reward.score)
            for (item, count) in reward.items { actor.inventory[item] = try checkedAdd(actor.inventory[item] ?? 0, count) }
            state.units[id] = actor
            events.append(GameEvent(source, actor: id, target: id, amount: reward.coins, detail: "金币；行动点实际变化\(actor.ap - oldAP)"))
            if reward.score != 0 { events.append(GameEvent("score", actor: id, target: id, amount: reward.score, detail: source)) }
        }
    }
    mutating func addScore(_ id: String, amount: Int, source: String, target: String?) throws {
        var actor = try unit(id); actor.score = try checkedAdd(actor.score, amount); state.units[id] = actor
        events.append(GameEvent("score", actor: id, target: target, amount: amount, detail: source))
    }
    mutating func rewardDefeats(_ ids: [String], killer: String?) throws {
        guard let killer else { return }
        let credited = try unit(killer)
        guard credited.kind == .player else { return }
        for id in ids {
            var defeated = try unit(id)
            if defeated.kind == .monster {
                guard !defeated.defeatRewarded else { continue }
                let definition = try catalog.monster(defeated.templateID)
                // Marking, all rolls and the complete payout belong to the same candidate state.
                defeated.defeatRewarded = true; state.units[id] = defeated
                // Personal loot (like a raid): every player in this fight gets the kill score and rolls each item
                // drop on their own; coins are shared out evenly. Outside a battle (a GM edit) only the killer.
                let fighters = state.battle.map { b in b.queue.filter { state.units[$0]?.kind == .player } } ?? []
                let looters = catalog.rules.personalLoot == true && fighters.contains(killer) ? fighters : [killer]
                for looter in looters {
                    try addScore(looter, amount: definition.score, source: definition.boss ? "bossKill" : "monsterKill", target: id)
                }
                // GM per-student drops: that student rolls their own list (its coins are theirs alone).
                for (looter, own) in (defeated.dropOverrides ?? [:]).sorted(by: { $0.key < $1.key }) where looters.contains(looter) {
                    for drop in own {
                        let roll: Int? = drop.percent == 0 || drop.percent == 100 ? nil : try state.random.next(upperBound: 100)
                        let won = drop.percent == 100 || roll.map({ $0 <= drop.percent }) == true
                        events.append(GameEvent("dropCheck", actor: looter, target: id, amount: roll ?? drop.percent, detail: "\(drop.itemID ?? "coins"): \(won ? "获得" : "未获得")"))
                        guard won else { continue }
                        var receiver = try unit(looter)
                        if let item = drop.itemID {
                            receiver.inventory[item] = try checkedAdd(receiver.inventory[item] ?? 0, drop.count)
                            events.append(GameEvent("drop", actor: looter, target: id, amount: drop.count, detail: item))
                        } else {
                            receiver.coins = try checkedAdd(receiver.coins, drop.coins)
                            events.append(GameEvent("drop", actor: looter, target: id, amount: drop.coins, detail: "coins"))
                        }
                        state.units[looter] = receiver
                    }
                }
                for drop in definition.drops {
                    if drop.itemID == nil {
                        let roll: Int? = drop.percent == 0 || drop.percent == 100 ? nil : try state.random.next(upperBound: 100)
                        let won = drop.percent == 100 || roll.map({ $0 <= drop.percent }) == true
                        events.append(GameEvent("dropCheck", actor: killer, target: id, amount: roll ?? drop.percent, detail: "coins: \(won ? "获得" : "未获得")"))
                        guard won else { continue }
                        for (i, looter) in looters.enumerated() {
                            let share = drop.coins / looters.count + (i < drop.coins % looters.count ? 1 : 0)
                            guard share > 0 else { continue }
                            var receiver = try unit(looter); receiver.coins = try checkedAdd(receiver.coins, share); state.units[looter] = receiver
                            events.append(GameEvent("drop", actor: looter, target: id, amount: share, detail: "coins"))
                        }
                        continue
                    }
                    for looter in looters where defeated.dropOverrides?[looter] == nil {
                        let roll: Int? = drop.percent == 0 || drop.percent == 100 ? nil : try state.random.next(upperBound: 100)
                        let won = drop.percent == 100 || roll.map({ $0 <= drop.percent }) == true
                        events.append(GameEvent("dropCheck", actor: looter, target: id, amount: roll ?? drop.percent,
                                                detail: "\(drop.itemID ?? "coins"): \(won ? "获得" : "未获得")"))
                        guard won, let item = drop.itemID else { continue }
                        var receiver = try unit(looter)
                        receiver.inventory[item] = try checkedAdd(receiver.inventory[item] ?? 0, drop.count)
                        state.units[looter] = receiver
                        events.append(GameEvent("drop", actor: looter, target: id, amount: drop.count, detail: item))
                    }
                }
            } else if state.battle?.kind == .teamPvp || state.battle?.kind == .freeForAll {
                guard GameRules.enemies(credited, defeated, in: state) else { continue }
                try addScore(killer, amount: catalog.rules.pvpKnockoutScore, source: "pvpKnockout", target: id)
            }
        }
    }
    mutating func equip(_ id: String, slot: ItemSlot, itemID: String?) throws {
        guard state.phase == .exploration, state.battle == nil else { throw GameError("战斗中不能换装。") }
        var actor = try unit(id)
        guard actor.kind == .player else { throw GameError("只给玩家换装。") }
        if let itemID {
            guard try catalog.item(itemID).slot == slot, (actor.inventory[itemID] ?? 0) > 0 else { throw GameError("装备槽位或背包数量不满足。") }
            if actor.inventory[itemID] == 1 { actor.inventory.removeValue(forKey: itemID) }
            else { actor.inventory[itemID]! -= 1 }
        }
        if let old = actor.equipment[slot] { actor.inventory[old] = try checkedAdd(actor.inventory[old] ?? 0, 1) }
        actor.equipment[slot] = itemID
        let stats = try GameRules.attributes(actor, catalog: catalog)
        actor.health = min(actor.health, stats.maximumHealth); actor.ap = min(actor.ap, stats.maximumAP)
        state.units[id] = actor
        events.append(GameEvent("equipment", target: id, detail: itemID ?? "卸下\(slot.rawValue)"))
    }

    mutating func checkOutcome() throws {
        guard let battle = state.battle else { return }
        // Only the fighters in this battle decide it (other teams elsewhere on the map stay out).
        let players = state.players.filter { $0.isAlive && battle.queue.contains($0.id) }
        if battle.kind == .pve {
            let enemies = battle.queue.compactMap { state.units[$0] }.filter { $0.kind == .monster && $0.isAlive }
            if enemies.isEmpty { try finish(winner: "players", byScore: false); return }
            if players.isEmpty { state.pauseReasons.insert(.allPlayersDown); state.battle?.current = nil }
            else { state.pauseReasons.remove(.allPlayersDown) }
        } else {
            // Only the fighters count: in a campaign duel the other teams elsewhere on the map stay out of it.
            let fighters = battle.duel == true ? players.filter { battle.queue.contains($0.id) } : players
            let factions = Set(fighters.map { GameRules.faction($0, in: state) })
            if factions.count == 1 { try finish(winner: factions.first, byScore: false); return }
            if factions.isEmpty { state.pauseReasons.insert(.noSurvivors); state.battle?.current = nil }
            else { state.pauseReasons.remove(.noSurvivors) }
        }
    }
    mutating func finish(winner: String?, byScore: Bool) throws {
        guard let battle = state.battle else { return }
        let individual = GameRules.rankings(state.players.map { ($0.id, $0.name, $0.score) })
        let teams = try GameRules.teamRankings(state)
        var winners = winner.map { [$0] } ?? []
        if byScore {
            let participantFactions = Set(state.players.map { GameRules.faction($0, in: state) })
            let ranking = battle.kind == .teamPvp ? teams : individual
            let competing = ranking.filter { participantFactions.contains($0.id) }
            if let first = competing.first { winners = competing.filter { $0.score == first.score }.map(\.id) }
        }
        state.lastOutcome = BattleOutcome(kind: battle.kind, winners: winners, scoreSettlement: byScore,
                                          personalRanking: individual, teamRanking: teams)
        if battle.duel == true { try settleDuel(battle, winner: winners.count == 1 ? winners[0] : nil) }
        // Shields last only for the battle they were raised in. A shield at the start of a battle can only
        // come from an item used beforehand (exploration), never from an earlier fight.
        for id in state.units.keys {
            state.units[id]?.damageBuff = nil
            if battle.queue.contains(id) { state.units[id]?.shield = 0 }
            if state.units[id]?.kind == .monster { state.units[id]?.active = false }
        }
        state.battle = nil; state.phase = battle.kind == .pve || battle.duel == true ? .exploration : .settlement
        state.pauseReasons.remove(.allPlayersDown); state.pauseReasons.remove(.noSurvivors)
        events.append(GameEvent("battleEnded", detail: winners.joined(separator: ",")))
    }
    mutating func nextActor() throws {
        guard var battle = state.battle else { return }
        func eligible(_ id: String, battle: BattleState, units: [String: GameUnit]) -> Bool {
            guard let unit = units[id] else { return false }
            return unit.isAlive && unit.ap > 0 && unit.canActFromRound <= battle.round && !battle.acted.contains(id)
        }
        if let current = battle.queue.first(where: { eligible($0, battle: battle, units: state.units) }) {
            battle.current = current; battle.onceSkillsThisTurn = []; state.battle = battle
            state.remainingSeconds = catalog.rules.decisionSeconds; return
        }
        // Nobody may act twice in a round. Dead players still receive their normal refill.
        let endedRound = battle.round
        for id in state.units.keys {
            if var buff = state.units[id]?.damageBuff, buff.appliedRound != endedRound {
                buff.roundsLeft -= 1
                state.units[id]?.damageBuff = buff.roundsLeft > 0 ? buff : nil
            }
        }
        battle.round = try checkedAdd(battle.round, 1); battle.acted = []; battle.onceSkillsThisTurn = []
        for id in battle.queue { var actor = try unit(id); try GameRules.refill(&actor, catalog: catalog); state.units[id] = actor }
        guard let current = battle.queue.first(where: { eligible($0, battle: battle, units: state.units) }) else { throw GameError("新轮没有可行动单位，队列需要教师处理。") }
        battle.current = current; state.battle = battle; state.remainingSeconds = catalog.rules.decisionSeconds
        events.append(GameEvent("round", amount: battle.round))
    }
}
