import Foundation

/// Absolute, per-player GM draft. Identity, class, team, position and equipped
/// slots are preserved; inventory quantities never modify catalog definitions.
public struct TeacherPlayerEdit:Codable,Equatable {
    public var name:String
    public var attributes:Attributes
    public var health:Int,shield:Int,ap:Int,coins:Int,score:Int
    public var inventory:[String:Int]
    public var skillUses:[String:Int]
    public var damageBuff:DamageBuff?
    public init(unit:GameUnit){
        name=unit.name;attributes=unit.baseAttributes
        health=unit.health;shield=unit.shield;ap=unit.ap;coins=unit.coins;score=unit.score
        inventory=unit.inventory;skillUses=unit.skillUses;damageBuff=unit.damageBuff
    }
}
extension Evaluation {
    mutating func editPlayer(_ id:String,value:TeacherPlayerEdit)throws {
        var player=try unit(id)
        guard player.kind == .player,!value.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              value.shield>=0,value.ap>=0,value.coins>=0,value.inventory.values.allSatisfy({$0>=0}) else{throw GameError("玩家名称、护盾、行动点、金币或背包数量无效。")}
        try GameCatalog.validateBase(value.attributes)
        for item in value.inventory.keys{_=try catalog.item(item)}
        player.name=value.name.trimmingCharacters(in:.whitespacesAndNewlines);player.baseAttributes=value.attributes
        player.shield=value.shield;player.ap=value.ap;player.coins=value.coins;player.score=value.score
        player.inventory=value.inventory.filter{$0.value>0};player.skillUses=value.skillUses;player.damageBuff=value.damageBuff
        state.units[id]=player
        // Preserve normal death/revival, including next-round eligibility and
        // clearing shield/buff on defeat. Never award a teacher kill to a player.
        try setHealth(id,value:value.health,killer:nil)
        events.append(GameEvent("teacherPlayerEdited",target:id,detail:"个人数值与背包绝对设置；身份/队伍/装备/仓库保留"))
    }
    mutating func grantPlayerSupplies(_ ids:[String],movement:Int,coins:Int,score:Int=0)throws {
        guard !ids.isEmpty,Set(ids).count==ids.count,movement>=0,coins>=0,score>=0,movement>0 || coins>0 || score>0 else{throw GameError("请选择奖励对象和非负发放数量。")}
        for id in ids {
            var player=try unit(id);guard player.kind == .player else{throw GameError("只能向玩家发放资源。")}
            player.coins=try checkedAdd(player.coins,coins);player.score=try checkedAdd(player.score,score);state.units[id]=player
            events.append(GameEvent("teacherPlayerGrant",target:id,amount:coins,detail:"移动+\(movement)"+(score>0 ? " 积分+\(score)":"")))
        }
    }
    mutating func grantPlayerResources(_ ids:[String],ap:Int,coins:Int)throws {
        guard !ids.isEmpty,Set(ids).count==ids.count,ap>=0,coins>=0,ap>0 || coins>0 else{throw GameError("请选择奖励对象和非负发放数量。")}
        for id in ids {
            var player=try unit(id);guard player.kind == .player else{throw GameError("只能向玩家发放资源。")}
            let maximum=try GameRules.attributes(player,catalog:catalog).maximumAP
            player.ap=try checkedAdd(player.ap,min(ap,max(0,maximum-player.ap)))
            player.coins=try checkedAdd(player.coins,coins);state.units[id]=player
            events.append(GameEvent("teacherPlayerGrant",target:id,amount:coins,detail:"行动点+\(ap)，按个人上限封顶"))
        }
    }
    mutating func setMonsterDrops(_ id:String,student:String,drops:[DropDefinition]?)throws {
        var monster=try unit(id)
        guard monster.kind == .monster else{throw GameError("只能调整怪物的掉落。")}
        guard try unit(student).kind == .player else{throw GameError("请选择一位学生。")}
        guard !monster.defeatRewarded else{throw GameError("这只怪物已经结算过掉落。")}
        if let drops {
            guard drops.count<=12 else{throw GameError("掉落最多12条。")}
            for d in drops {
                guard (0...100).contains(d.percent) else{throw GameError("掉落概率须为0—100%。")}
                if let item=d.itemID {
                    _=try catalog.item(item)
                    guard (1...99).contains(d.count),d.coins==0 else{throw GameError("物品数量须为1—99。")}
                } else {
                    guard (1...9999).contains(d.coins) else{throw GameError("金币掉落须为1—9999。")}
                }
            }
        }
        var all=monster.dropOverrides ?? [:]
        all[student]=drops
        monster.dropOverrides=all.isEmpty ? nil:all;state.units[id]=monster
        events.append(GameEvent("teacherMonsterDrops",actor:student,target:id,detail:drops == nil ? "恢复默认掉落":"\(drops!.count)条掉落"))
    }
    /// Cleared places come back: only places nobody stands on, never a camp or a boss, each one cleared.
    mutating func refreshNodes(_ list:[NodeRefresh])throws {
        guard state.battle==nil else{throw GameError("请在战斗外刷新地点。")}
        guard !list.isEmpty,Set(list.map(\.node)).count==list.count else{throw GameError("没有要刷新的地点。")}
        for r in list {
            guard let i=state.map.nodes.firstIndex(where:{$0.id==r.node}) else{throw GameError("地点不存在。")}
            let node=state.map.nodes[i]
            guard !state.players.contains(where:{$0.nodeID==r.node}) else{throw GameError("有人站在 \(node.name)，不能刷新。")}
            switch node.kind {
            case .combat:
                guard !state.units.values.contains(where:{$0.kind == .monster && $0.nodeID==r.node && $0.isAlive}) else{throw GameError("\(node.name) 还有怪物。")}
                guard let templates=r.monsters,(1...3).contains(templates.count) else{throw GameError("请给战斗点选 1—3 只怪物。")}
                // The fallen monsters leave; the new ones take their numbers (m-<node>-1…3).
                for (k,u) in state.units where u.kind == .monster && u.nodeID==r.node {state.units[k]=nil}
                let used=0
                let level=state.effectiveDifficulty
                for (k,template) in templates.enumerated() {
                    let def=try catalog.monster(template)
                    guard !def.boss else{throw GameError("刷新不出首领。")}
                    let uid="m-\(r.node)-\(used+k+1)"
                    guard state.units[uid]==nil else{throw GameError("怪物编号重复。")}
                    var m=try GameFactory.monster(id:uid,templateID:template,nodeID:r.node,catalog:catalog)
                    m.baseAttributes=level.monsterAttributes(def.attributes);m.health=m.baseAttributes.maximumHealth
                    m.shield=level.scaledShield(def.shield)
                    state.units[uid]=m
                }
            case .reward:
                guard node.rewardCompleted,let reward=r.reward,reward.coins>=0,reward.score>=0 else{throw GameError("\(node.name) 的补给还没领，或没有新补给。")}
                state.map.nodes[i].reward=reward;state.map.nodes[i].rewardCompleted=false
            case .empty:
                guard node.siteResolved==true,let site=r.site else{throw GameError("\(node.name) 的事件还没完成。")}
                try site.validate()
                state.map.nodes[i].siteConfiguration=site;state.map.nodes[i].siteResolved=nil
            case .start,.boss:
                throw GameError("营地和首领不会刷新。")
            }
            events.append(GameEvent("nodeRefreshed",detail:String(r.node)))
        }
    }
}
