import Foundation
import ClassroomGameCore

public extension CampaignSiteRules {
    /// The empty places a new trip turns into mini-game spots: about one in three (none with fewer than two empty
    /// places), taken from the most common seeded service first so shops, lost satchels and springs all stay.
    static func arcadeNodes(map:GameMap)->[Int] {
        let empties=map.nodes.filter{$0.kind == .empty && $0.siteConfiguration == nil}
        guard empties.count>=2 else{return []}
        let want=max(1,empties.count/3)
        func mix(_ id:Int)->UInt64 {
            var v=map.seed ^ (UInt64(truncatingIfNeeded:id) &* 0xd6e8feb86659fd93) ^ 0x41524341444531
            v=(v ^ (v >> 31)) &* 0x94d049bb133111eb
            return v ^ (v >> 29)
        }
        var groups=Dictionary(grouping:empties){kind(node:$0,seed:map.seed)!}.mapValues{$0.sorted{mix($0.id)<mix($1.id)}}
        var picked:[Int]=[]
        while picked.count<want {
            // The biggest group gives one up while it has more than one; the order inside a group is seeded.
            guard let key=groups.filter({$0.value.count>1}).max(by:{a,b in a.value.count==b.value.count ? a.key.rawValue>b.key.rawValue:a.value.count<b.value.count})?.key else{break}
            picked.append(groups[key]!.removeFirst().id)
        }
        if picked.isEmpty,let any=empties.min(by:{mix($0.id)<mix($1.id)}) {picked.append(any.id)}
        return picked.sorted()
    }
}

public extension MeadowCampaignSession {
    /// GM: what a monster drops (nil: back to its catalog drops).
    @discardableResult func setMonsterDrops(_ id:String,drops:[DropDefinition]?)throws->OperationReceipt {
        try engine.apply(.setMonsterDrops(unit:id,drops:drops))
    }
    /// The drops a monster will roll when it falls.
    func monsterDrops(_ id:String)->[DropDefinition] {
        guard let u=engine.state.units[id],u.kind == .monster else{return []}
        return u.dropOverride ?? ((try? engine.catalog.monster(u.templateID).drops) ?? [])
    }
    static func siteSummary(layout:GeneratedMeadowMap)->String {
        let names:[CampaignSiteKind:String]=[.shop:"行商",.satchel:"失物",.spring:"清泉",.arcade:"小游戏"]
        let rows=layout.map.nodes.filter{$0.kind == .empty}.map{node in "#\(node.id) \(names[CampaignSiteRules.kind(node:node,seed:layout.map.seed)!]!)"}
        return "营地可交易；空地点服务由地图种子固定（不新增节点）："+(rows.isEmpty ? "无空地点，无额外事件。":rows.joined(separator:"、"))
    }
    @discardableResult func configureSite(node:Int,configuration:CampaignSiteConfiguration)throws->OperationReceipt {
        guard canManageInventory else{throw GameError("请先停下移动并结束战斗，再编辑地点。")};return try engine.apply(.configureCampaignSite(node:node,configuration:configuration))
    }
    func siteKind(node:Int)->CampaignSiteKind? {
        guard let n=engine.state.map.nodes.first(where:{$0.id==node}) else{return nil}
        return CampaignSiteRules.kind(node:n,seed:engine.state.map.seed)
    }
    func siteAvailable(actor:String)->Bool {
        guard canManageInventory,travel==nil,let u=engine.state.units[actor],u.isAlive,
              let node=engine.state.map.nodes.first(where:{$0.id==u.nodeID}),let kind=siteKind(node:node.id) else{return false}
        return kind == .shop || node.siteResolved != true
    }
    @discardableResult func tradeAtSite(actor:String,item:String,buy:Bool,id:String=UUID().uuidString)throws->OperationReceipt {
        guard canManageInventory else{throw GameError("请先暂停移动、结束战斗后交易。")}
        return try engine.apply(.tradeCampaignSite(actor:actor,item:item,buy:buy),id:id)
    }
    /// One spin of the shop's prize wheel; the receipt's "lottery" event carries the winning slot (amount).
    /// One spin of a teacher-made wheel (anywhere outside a fight); the drawn slot is the receipt event's amount.
    @discardableResult func spinCustomWheel(actor:String,wheel:CustomWheel,id:String=UUID().uuidString)throws->OperationReceipt {
        try engine.apply(.customWheel(actor:actor,wheel:wheel),id:id)
    }
    @discardableResult func spinLottery(actor:String,tier:Int,id:String=UUID().uuidString)throws->OperationReceipt {
        guard canManageInventory else{throw GameError("请先暂停移动、结束战斗后抽奖。")}
        return try engine.apply(.campaignLottery(actor:actor,tier:tier),id:id)
    }
    /// A free spin given as a prize (a mini-game win): any tier, no coins, anywhere outside a fight.
    @discardableResult func spinRewardLottery(actor:String,tier:Int,id:String=UUID().uuidString)throws->OperationReceipt {
        guard canManageInventory else{throw GameError("请先暂停移动、结束战斗后抽奖。")}
        return try engine.apply(.rewardLottery(actor:actor,tier:tier),id:id)
    }
    @discardableResult func resolveSite(actor:String,accept:Bool,id:String=UUID().uuidString)throws->OperationReceipt {
        guard canManageInventory,travel==nil else{throw GameError("请抵达地点、结束战斗后处理事件。")}
        return try engine.apply(.resolveCampaignSite(actor:actor,accept:accept),id:id)
    }
}
