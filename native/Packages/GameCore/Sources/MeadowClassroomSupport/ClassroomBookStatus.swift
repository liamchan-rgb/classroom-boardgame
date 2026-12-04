import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import ClassroomGameCore
import MeadowWorldSupport

/// Deliberately excludes inventory, GM drafts, notes, permissions and history.
public struct ClassroomBookPlayerStatus:Codable,Equatable,Identifiable {
    public let id:String,name:String
    public let health:Int,maximumHealth:Int,ap:Int,maximumAP:Int,coins:Int
    /// The player's team movement bar in steps (what the picture-book bar grants).
    public var movement=0,maximumMovement=0
    /// Points, and the team (its colour on the card).
    public var score=0
    public var team:String?=nil
    public init(unit:GameUnit,catalog:GameCatalog,movement:(remaining:Double,capacity:Double)?=nil)throws {
        let stats=try GameRules.attributes(unit,catalog:catalog)
        id=unit.id;name=unit.name;health=unit.health;maximumHealth=stats.maximumHealth
        ap=unit.ap;maximumAP=stats.maximumAP;coins=unit.coins;score=unit.score;team=unit.teamID
        if let movement {self.movement=MeadowMovementRules.steps(movement.remaining);maximumMovement=MeadowMovementRules.steps(movement.capacity)}
    }
}
/// Floating status cards over the bottom of a picture-book page: one row up to four players, two rows for
/// five to seven (3+2, 3+3, 4+3). Cards keep a compact width instead of stretching across the screen.
public struct ClassroomBookCardLayout:Equatable {
    public let rows:[Int]
    public let card:CGSize
    public let spacing:CGFloat
}
public enum ClassroomBookStatusLayout {
    public static func cards(in host:CGSize,players:Int)->ClassroomBookCardLayout? {
        guard host.width.isFinite,host.height.isFinite,host.width>0,host.height>0,(1...7).contains(players) else{return nil}
        let columns=players<=4 ? players:(players+1)/2
        var rows=[Int](),left=players
        while left>0 {let n=min(columns,left);rows.append(n);left-=n}
        let spacing=max(4,host.height*0.012)
        let height=max(44,host.height*(rows.count==1 ? 0.11:0.095))
        let fit=(host.width*0.94-CGFloat(columns-1)*spacing)/CGFloat(columns)
        let width=max(80,min(host.width*0.24,height*2.8,fit))
        return ClassroomBookCardLayout(rows:rows,card:CGSize(width:width,height:height),spacing:spacing)
    }
    /// Compact frosted player strip in the bottom-right corner of the game map: tighter than the book view
    /// and bounded to the right ~62% of the frame so the top-left encounter preview stays clear.
    public static func compactCards(in host:CGSize,players:Int)->ClassroomBookCardLayout? {
        guard host.width.isFinite,host.height.isFinite,host.width>0,host.height>0,(1...7).contains(players) else{return nil}
        let columns=players<=4 ? players:(players+1)/2
        var rows=[Int](),left=players
        while left>0 {let n=min(columns,left);rows.append(n);left-=n}
        let spacing=max(3,host.height*0.008)
        let height=max(36,host.height*(rows.count==1 ? 0.084:0.076))
        let fit=(host.width*0.62-CGFloat(columns-1)*spacing)/CGFloat(columns)
        let width=max(72,min(host.width*0.175,height*2.8,fit))
        return ClassroomBookCardLayout(rows:rows,card:CGSize(width:width,height:height),spacing:spacing)
    }
    public static let heightFraction=0.09
    public static func height(in host:CGSize,players:Int)->CGFloat {
        guard host.width.isFinite,host.height.isFinite,host.width>0,host.height>0,(1...7).contains(players) else{return 0}
        return host.height*heightFraction
    }
}
public extension ClassroomGameBackend {
    var bookPlayers:[ClassroomBookPlayerStatus] {
        guard let c=campaign else{return []}
        return c.engine.state.players.compactMap{try? .init(unit:$0,catalog:c.engine.catalog,movement:c.movement(team:$0.teamID))}
    }
    var canUndoTeacherAction:Bool {
        guard let command=campaign?.engine.history.last?.command else{return false}
        switch command {case .editPlayer,.grantPlayerResources,.grantPlayerSupplies,.grantPlayerRewards,.setMonsterDrops:return true;default:return false}
    }
    func undoTeacherAction(role:ClassroomRole)throws {
        try Self.requireTeacher(role)
        guard let c=campaign,!c.isCompleted,canUndoTeacherAction else{throw GameError("最近操作不是GM修改或绘本发放，不能从此入口撤销。")}
        switch c.engine.history.last?.command {
        case .grantPlayerSupplies?,.grantPlayerRewards?:try c.undoSuppliesGrant();return
        default:break
        }
        _=try c.engine.undoPreservingPresentationPause()
    }
    func editPlayer(_ id:String,value:TeacherPlayerEdit,role:ClassroomRole)throws {
        try Self.requireTeacher(role)
        guard let c=campaign,!c.isCompleted else{throw GameError("请先开始未结算的行程。")}
        guard !(value.health==0 && c.travel?.actors.contains(id)==true) else{throw GameError("该成员仍在道路上，请抵达建筑节点后再设为倒地。")}
        _=try c.engine.apply(.editPlayer(unit:id,value:value))
    }
    func grantPlayers(_ ids:[String],ap:Int,coins:Int,role:ClassroomRole)throws {
        try Self.requireTeacher(role)
        guard let c=campaign,!c.isCompleted else{throw GameError("请先开始未结算的行程。")}
        _=try c.engine.apply(.grantPlayerResources(actors:ids,ap:ap,coins:coins))
    }
    /// Picture-book grant: coins per player and movement steps for their teams' bars.
    func grantSupplies(_ ids:[String],movement:Int,coins:Int,score:Int=0,role:ClassroomRole)throws {
        try Self.requireTeacher(role)
        guard let c=campaign,!c.isCompleted else{throw GameError("请先开始未结算的行程。")}
        _=try c.grantSupplies(actors:ids,movementSteps:movement,coins:coins,score:score)
    }
}
