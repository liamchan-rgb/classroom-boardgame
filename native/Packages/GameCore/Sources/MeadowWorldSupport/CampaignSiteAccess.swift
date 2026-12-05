import Foundation
import ClassroomGameCore

public extension MeadowCampaignSession {
    /// GM: what a monster drops for one student (nil: back to the catalog drops); teammates are not affected.
    @discardableResult func setMonsterDrops(_ id:String,student:String,drops:[DropDefinition]?)throws->OperationReceipt {
        try engine.apply(.setMonsterDrops(unit:id,student:student,drops:drops))
    }
    /// The drops `student` rolls when the monster falls: their GM list, or the catalog's item drops.
    func monsterDrops(_ id:String,student:String)->[DropDefinition] {
        guard let u=engine.state.units[id],u.kind == .monster else{return []}
        if let own=u.dropOverrides?[student] {return own}
        return ((try? engine.catalog.monster(u.templateID).drops) ?? []).filter{$0.itemID != nil}
    }
    static func siteSummary(layout:GeneratedMeadowMap)->String {
        let names:[CampaignSiteKind:String]=[.shop:"行商",.satchel:"失物",.spring:"清泉",.arcade:"小游戏"]
        let rows=layout.map.nodes.filter{$0.kind == .empty}.map{node in "#\(node.id) \(names[CampaignSiteRules.kind(node:node,seed:layout.map.seed)!]!)"}
        return "营地可交易；空地点为行商或小游戏点（由地图种子固定）："+(rows.isEmpty ? "无空地点。":rows.joined(separator:"、"))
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
