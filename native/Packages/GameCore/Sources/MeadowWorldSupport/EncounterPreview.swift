import Foundation
import ClassroomGameCore

public struct MeadowMonsterReadout:Codable,Equatable {
    public let id:String,templateID:String,name:String
    public let health:Int,maximumHealth:Int,shield:Int,baseAP:Int
    public let attack:String,skills:[String]
}
public struct MeadowEncounterReadout:Codable,Equatable {
    public let nodeID:Int,title:String,boss:Bool
    public let monsters:[MeadowMonsterReadout]
    public let canInteract:Bool
    public var participantCount:Int?=nil
    public var cleared:Bool {monsters.allSatisfy{$0.health==0}}
}
public extension MeadowCampaignSession {
    func rewardSummary(node id:Int)throws->String? {
        guard let node=engine.state.map.nodes.first(where:{$0.id==id}),node.kind == .reward,let reward=node.reward else{return nil}
        let items=try reward.items.keys.sorted().map{try engine.catalog.item($0).name+" ×\(reward.items[$0]!)"}
        return (node.rewardCompleted ? "此处补给已领取。\n":"")+"每位存活领取者各获：\n金币 \(reward.coins) · 积分 \(reward.score)\n"+(items.isEmpty ? "物品：无":items.joined(separator:"\n"))
    }
    /// Read saved units, never the new-game planner; scales dynamically for the selected party's alive member count
    /// so teachers see the actual battle stats before engaging.
    func encounterPreview(node id:Int,actor:String?=nil)throws->MeadowEncounterReadout? {
        guard let node=engine.state.map.nodes.first(where:{$0.id==id}),node.kind == .combat || node.kind == .boss else{return nil}
        let catalog=engine.catalog
        let chosenID=actor ?? selectedPlayerID
        let player=engine.state.units[chosenID]
        let teamAlive=engine.state.players.filter{$0.isAlive && $0.teamID == player?.teamID}.count
        let participants=PartyScaling.clampedParticipants(max(1,teamAlive))
        let difficulty=engine.state.effectiveDifficulty
        let rawMonsters=engine.state.units.values.filter{$0.kind == .monster && $0.nodeID==id}.sorted{$0.id<$1.id}
        let aliveEnemies=max(1,rawMonsters.filter{$0.health>0}.count)
        let monsters=try rawMonsters.map { unit -> MeadowMonsterReadout in
            let definition=try catalog.monster(unit.templateID),stats=try GameRules.attributes(unit,catalog:catalog),dice=definition.attack.dice
            let targetAttrs=difficulty.monsterAttributes(definition.attributes,participants:participants,enemyCount:aliveEnemies)
            let maxHP=targetAttrs.maximumHealth
            let storedMax=max(1,stats.maximumHealth)
            let estHP:Int
            if unit.health==0 { estHP=0 }
            else if unit.health>=storedMax { estHP=maxHP }
            else { estHP=min(maxHP,max(1,(unit.health*maxHP+storedMax/2)/storedMax)) }
            let estShield:Int
            if unit.shield==0 { estShield=0 }
            else {
                let targetShield=difficulty.scaledShield(definition.shield,participants:participants)
                let baseShield=max(1,difficulty.scaledShield(definition.shield,participants:2))
                if unit.health>=storedMax && (unit.shield==baseShield || unit.shield==definition.shield) { estShield=targetShield }
                else { estShield=min(targetShield,max(1,(unit.shield*targetShield+baseShield/2)/baseShield)) }
            }
            let flat=dice.flat+targetAttrs.damage
            let formula="\(dice.count)D\(dice.sides)"+(flat==0 ? "":(flat>0 ? "+":"")+String(flat))
            return .init(id:unit.id,templateID:unit.templateID,name:unit.name,health:estHP,maximumHealth:maxHP,shield:estShield,baseAP:stats.baseAP,attack:formula,skills:try definition.skills.map{try catalog.skill($0).name})
        }
        let available = !isCompleted && travel==nil && engine.state.battle==nil && player?.isAlive==true && player?.nodeID==id && monsters.contains{$0.health>0}
        return .init(nodeID:id,title:node.name,boss:node.kind == .boss,monsters:monsters,canInteract:available,participantCount:participants)
    }
}
