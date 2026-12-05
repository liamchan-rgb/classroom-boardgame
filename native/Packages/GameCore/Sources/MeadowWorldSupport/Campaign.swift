import Foundation
import ClassroomGameCore

public enum MeadowMovementRules {
    public static let distancePerMaximumAP:Double=50
    public static let distancePerCoin:Double=50
    /// One coin-bought refill tops the bar up completely and always costs this much (teacher refills stay free).
    public static let refillPrice=80
    /// The bar is shown and granted in steps; one step keeps the old distance of one point of maximum AP.
    public static let distancePerStep:Double=distancePerMaximumAP
    public static func steps(_ distance:Double)->Int {Int((max(0,distance)/distancePerStep).rounded())}
    /// Steps to one decimal ("1.5"), whole numbers without one ("2").
    public static func stepText(_ distance:Double)->String {
        let v=(max(0,distance)/distancePerStep*10).rounded()/10
        return v==v.rounded() ? String(Int(v)):String(format:"%.1f",v)
    }
    public static func capacity(_ archive:GameArchive,team:String?=nil)->Double {
        let values=archive.state.players.filter{team==nil || $0.teamID==team}.compactMap{try? GameRules.attributes($0,catalog:archive.catalog).maximumAP}
        guard !values.isEmpty else{return 0}
        return values.map(Double.init).reduce(0,+)/Double(values.count)*distancePerMaximumAP
    }
}
/// A move that stopped at a node because the bar could not walk the next road.
/// A move that ended because the bar ran out: at `node`, or on the road (`node` nil) on the way to `destination`.
public struct MeadowTravelCut:Equatable {
    public let node:Int?,destination:Int?
}
public struct MeadowCampaignMovement:Codable,Equatable {
    public var scale:Double?=MeadowMovementRules.distancePerMaximumAP
    public var remaining:Double
    public var totalDistance:Double=0
    public var manualRefills:Int=0
    public var purchasedRefills:Int=0
    public init(remaining:Double){self.remaining=remaining}
}
public struct MeadowCampaignTravel: Codable, Equatable {
    public let id:String
    public let actors:[String]
    public let path:[Int]
    public var leg:Int=0
    public var distance:Double=0
    public var paused=false
    public var stopDistance:Double?=nil
}
public struct MeadowCampaignCamera:Codable,Equatable {
    public var x:Double,y:Double,zoom:Double
    public init(x:Double,y:Double,zoom:Double=1){self.x=x;self.y=y;self.zoom=zoom}
    func validate()throws {guard x.isFinite,y.isFinite,zoom.isFinite,(1...3).contains(zoom) else{throw GameError("镜头数据无效。")}}
}
public struct MeadowCampaignCompletion:Codable,Equatable {
    public let id:String,gameID:String,outcome:String
    public let completedAt:Date
    public let players:[GameUnit]
    public let exploredNodes:Int,totalNodes:Int,clearedEncounters:Int,totalEncounters:Int,collectedRewards:Int,totalRewards:Int
    public let distance:Double,movementCoins:Int,historyCount:Int
}
public struct MeadowCampaignSave:Codable,Equatable {
    public var checkpoints:[MeadowCampaignCheckpoint]?=nil
    public var movementBalances:[String:Double]?=nil
    /// Paused road cursors of teams that are not currently selected, keyed by team ID.
    public var parkedTravels:[String:MeadowCampaignTravel]?=nil
    public var movementTeam:String {archive.state.units[selectedPlayerID ?? "p1"]?.teamID ?? "party"}
    public var movementLimit:Double {MeadowMovementRules.capacity(archive,team:movementTeam)}
    public var completion:MeadowCampaignCompletion?=nil
    /// Teacher-imported multiple-choice questions; when present, roadside-find events on the map become quiz events.
    public var quizBank:[QuizQuestion]?=nil
    /// Old saves only (who had which portion of exclusive questions); read and kept, no longer used.
    public var quizPortions:[String:String]?=nil
    /// Optional class roster name associated with this campaign (used for per-class Endless Trial Tower records & heirlooms).
    public var className:String?=nil
    /// The day (yyyy-MM-dd) the trip was last opened for a lesson; a new day refreshes some cleared places.
    public var lessonDay:String?=nil
    public var formatVersion=1
    public let layout:GeneratedMeadowMap
    public var archive:GameArchive
    public var travel:MeadowCampaignTravel?
    public var camera:MeadowCampaignCamera?
    public var movement:MeadowCampaignMovement?=nil
    public var selectedPlayerID:String?=nil
    public let appearanceID:String
    public func validate(fullHistory:Bool=true) throws {
        try archive.validate(fullHistory:fullHistory);try layout.configuration.validate();try layout.map.validate()
        guard formatVersion==1,layout.generatorVersion==3,["forester","wayfarer"].contains(appearanceID),
              layout.coordinateHeight.isFinite,layout.coordinateHeight>0,
              // A team duel (two teams on one node) is a saved battle too.
              [.exploration,.pve].contains(archive.state.phase) || (archive.state.phase == .teamPvp && archive.state.battle?.duel == true),
              archive.state.battle == nil || archive.state.battle?.kind == .pve || (archive.state.battle?.kind == .teamPvp && archive.state.battle?.duel == true),
              (1...6).contains(archive.state.players.filter{!$0.host}.count),archive.state.players.filter({$0.host}).count<=1,
              archive.state.players.allSatisfy({$0.host ? $0.id=="p7":(1...6).map{"p\($0)"}.contains($0.id)}),MeadowCampaignSession.isKnownCatalog(archive.catalog),
              archive.state.map.nodes.map(\.id)==layout.map.nodes.map(\.id),archive.state.map.roads==layout.map.roads else {throw GameError("探索存档与当前地图或规则不匹配。")}
        if let checkpoints {
            let operations=Set(archive.history.map(\.id))
            guard Set(checkpoints.map(\.operationID)).count==checkpoints.count,checkpoints.allSatisfy({operations.contains($0.operationID)}) else{throw GameError("历史移动快照无效。")}
        }
        let ids=Set(layout.map.nodes.map(\.id))
        let assets=MeadowMapGenerator.supportedAssets
        guard layout.props.allSatisfy({assets.contains($0.asset)}),archive.state.units.values.filter({$0.kind == .monster}).allSatisfy({u in
            archive.catalog.monsters.contains(where:{$0.id==u.templateID}) && (u.id=="m-\(u.nodeID)-1" || u.id=="m-\(u.nodeID)-2" || u.id=="m-\(u.nodeID)-3")
        }) else {throw GameError("探索资源或怪物数据不受支持。")}
        guard Set(layout.props.compactMap(\.nodeID))==ids,layout.props.allSatisfy({$0.x.isFinite && $0.y.isFinite && $0.width.isFinite && $0.width>0}),
              layout.roads.count==layout.map.roads.count,layout.roads.allSatisfy({$0.points.count>=2 && $0.points.allSatisfy{$0.x.isFinite && $0.y.isFinite}}) else {throw GameError("探索布局数据无效。")}
        for node in archive.state.map.nodes {
            guard let original=layout.map.nodes.first(where:{$0.id==node.id}),node.x==original.x,node.y==original.y,node.kind==original.kind,
                  layout.props.filter({$0.nodeID==node.id}).count==1 else {throw GameError("探索节点不匹配。")}
        }
        if let balances=movementBalances {guard balances.allSatisfy({!$0.key.isEmpty && $0.value.isFinite && $0.value>=0}) else{throw GameError("分队移动条无效。")}}
        if let movement {
            guard movement.remaining.isFinite,movement.remaining>=0,movement.remaining<=movementLimit*(movement.scale ?? 150)/MeadowMovementRules.distancePerMaximumAP+0.000001,
                  (movement.scale ?? 150).isFinite,(movement.scale ?? 150)>0,movement.totalDistance.isFinite,movement.totalDistance>=0,movement.manualRefills>=0,movement.purchasedRefills>=0 else{throw GameError("移动条存档无效。")}
        }
        if let result=completion {
            let encounters=archive.state.map.nodes.filter{$0.kind == .combat || $0.kind == .boss}.count
            guard UUID(uuidString:result.id) != nil,result.gameID==archive.state.gameID,result.completedAt.timeIntervalSince1970.isFinite,
                  result.players==archive.state.players,result.historyCount==archive.history.count,archive.state.battle==nil,travel==nil,(parkedTravels ?? [:]).isEmpty,
                  result.exploredNodes==archive.state.map.revealed.count,result.totalNodes==archive.state.map.nodes.count,
                  result.totalEncounters==encounters,result.clearedEncounters==archive.state.map.nodes.filter({n in (n.kind == .combat || n.kind == .boss) && !archive.state.units.values.contains{$0.kind == .monster && $0.isAlive && $0.nodeID==n.id}}).count,
                  result.collectedRewards==archive.state.map.nodes.filter({$0.kind == .reward && $0.rewardCompleted}).count,
                  result.totalRewards==archive.state.map.nodes.filter({$0.kind == .reward}).count,
                  result.distance==(movement?.totalDistance ?? 0),result.distance.isFinite,result.distance>=0,result.movementCoins>=0,
                  ["victory","defeat"].contains(result.outcome) else{throw GameError("行程结算与存档不一致。")}
        }
        if let result=completion {
            if result.outcome=="victory" {
                guard !archive.state.units.values.contains(where:{$0.kind == .monster && $0.isAlive}),
                      (result.totalEncounters>0 || archive.state.map.nodes.allSatisfy({archive.state.map.revealed.contains($0.id)})),
                      case let camps=Set(archive.state.map.nodes.filter({$0.kind == .start}).map(\.id)),!camps.isEmpty,
                      !archive.state.players.filter(\.isAlive).isEmpty,archive.state.players.filter(\.isAlive).allSatisfy({camps.contains($0.nodeID)}) else{throw GameError("通关条件未达成。")}
            }else{guard !archive.state.players.contains(where: \.isAlive) else{throw GameError("队伍未全员倒地。")}}
        }
        if let selectedPlayerID {guard archive.state.players.contains(where:{$0.id==selectedPlayerID}) else{throw GameError("操作成员无效。")}}
        if let quizBank {guard quizBank.count<=2000 else{throw GameError("题库最多2000题。")};for q in quizBank{try q.validate()}}
        if let quizPortions {
            let players=Set(archive.state.players.map(\.id))
            guard quizPortions.count<=200,quizPortions.allSatisfy({$0.key.count<=20 && ($0.value.isEmpty || players.contains($0.value))}) else{throw GameError("专属题分配无效。")}
        }
        try camera?.validate()
        if let t=travel {try validateTravel(t,parked:false)}
        if let parked=parkedTravels {
            var seen=Set(travel?.actors ?? [])
            for (team,t) in parked {
                guard !team.isEmpty,t.paused,team != travel.flatMap({archive.state.units[$0.actors[0]].map{$0.teamID ?? "party"}}),
                      t.actors.allSatisfy({archive.state.units[$0].map{($0.teamID ?? "party")==team}==true}),seen.isDisjoint(with:t.actors) else{throw GameError("分队暂停行程无效。")}
                seen.formUnion(t.actors);try validateTravel(t,parked:true)
            }
        }
    }
    func validateTravel(_ t:MeadowCampaignTravel,parked:Bool)throws {
        if let stop=t.stopDistance {
            guard stop.isFinite,stop>0,let last=t.path.last,t.path.count>=2,let p=Self.road(layout,from:t.path[t.path.count-2],to:last),stop<Self.length(p) else{throw GameError("道路目标无效。")}
        }
        guard parked || archive.state.battle==nil,!t.id.isEmpty,!t.actors.isEmpty,Set(t.actors).count==t.actors.count,
              t.path.count>=2,t.leg>=0,t.leg<t.path.count-1,t.distance.isFinite,t.distance>=0,
              t.actors.allSatisfy({archive.state.units[$0]?.kind == .player && (parked || archive.state.units[$0]?.isAlive==true) && (archive.state.units[$0]?.nodeID==t.path[t.leg] || archive.state.units[$0]?.nodeID==t.path[t.leg+1])}),
              (1..<t.path.count).allSatisfy({archive.state.map.neighbors(t.path[$0-1]).contains(t.path[$0])}),
              let points=Self.road(layout,from:t.path[t.leg],to:t.path[t.leg+1]),t.distance<Self.length(points)+0.000001 else {throw GameError("存档中的移动游标无效。")}
    }
    /// Checks (all but the older history states, which were checked when made or read) and encodes.
    public func encoded()throws->Data {try validate(fullHistory:false);let e=JSONEncoder();e.outputFormatting=[.sortedKeys];return try e.encode(self)}
    public static func decoded(_ bytes:Data)throws->Self {let s=try JSONDecoder().decode(Self.self,from:bytes);try s.validate();return s}
    static func road(_ layout:GeneratedMeadowMap,from:Int,to:Int)->[MeadowWorldPoint]? {
        guard let r=layout.roads.first(where:{($0.from==from && $0.to==to)||($0.to==from && $0.from==to)}) else{return nil}
        return r.from==from ? r.points:Array(r.points.reversed())
    }
    static func length(_ p:[MeadowWorldPoint])->Double {zip(p,p.dropFirst()).map{hypot($0.1.x-$0.0.x,$0.1.y-$0.0.y)}.reduce(0,+)}
}
public final class MeadowCampaignStore {
    public let url:URL
    public init(url:URL){self.url=url}
    public func read()throws->MeadowCampaignSave? {MeadowCampaignSession.flushPendingSaves();return FileManager.default.fileExists(atPath:url.path) ? try .decoded(Data(contentsOf:url)):nil}
    @discardableResult public func preserveCompletedCampaign()throws->URL? {
        guard let save=try read(),let result=save.completion else{return nil}
        let folder=url.deletingLastPathComponent().appendingPathComponent("Completed",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let target=folder.appendingPathComponent(result.id+".json");try save.encoded().write(to:target,options:.atomic);return target
    }
    public func completedCampaigns()throws->[MeadowCampaignSave] {try completedHistory().saves}
    public func completedHistory()throws->MeadowCampaignHistory {
        var values=[String:MeadowCampaignSave]()
        var issues=[MeadowCampaignReadIssue]()
        let folder=url.deletingLastPathComponent().appendingPathComponent("Completed",isDirectory:true)
        if FileManager.default.fileExists(atPath:folder.path){for file in try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil) where file.pathExtension=="json" {
            do {
                let save=try MeadowCampaignSave.decoded(Data(contentsOf:file))
                if let result=save.completion {
                    if let old=values[save.archive.state.gameID]?.completion,old.completedAt>result.completedAt{continue}
                    values[save.archive.state.gameID]=save
                }
            }catch{issues.append(.init(file:file.lastPathComponent,message:error.localizedDescription))}
        }}
        do{if let current=try read(),current.completion != nil{values[current.archive.state.gameID]=current}}
        catch{issues.append(.init(file:url.lastPathComponent,message:error.localizedDescription))}
        return .init(saves:values.values.sorted{let a=$0.completion!,b=$1.completion!;return a.completedAt==b.completedAt ? a.id<b.id:a.completedAt>b.completedAt},issues:issues.sorted{$0.file<$1.file})
    }
    public func write(_ data:Data)throws {try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true);try data.write(to:url,options:.atomic)}
}
private final class CampaignWriter {
    var snapshot:MeadowCampaignSave
    let persist:((Data)throws->Void)?
    var closingAsDefeat=false
    init(_ snapshot:MeadowCampaignSave,persist:((Data)throws->Void)?){self.snapshot=snapshot;self.persist=persist}
    func write(_ value:MeadowCampaignSave)throws {
        var next=value
        try next.camera?.validate()
        let key=next.movementTeam,limit=next.movementLimit
        if next.movementBalances==nil{next.movementBalances=[:]}
        for team in next.archive.state.teams where next.movementBalances?[team.id]==nil {
            let value=min(next.movement?.remaining ?? 0,MeadowMovementRules.capacity(next.archive,team:team.id))
            next.movementBalances?[team.id]=value
        }
        if next.movementBalances != nil,let amount=next.movement?.remaining {next.movementBalances?[key]=min(amount,limit)}
        if let amount=next.movement?.remaining {next.movement?.remaining=min(amount,limit)}
        let ids=Set(next.archive.history.map(\.id))
        next.checkpoints=(next.checkpoints ?? []).filter{ids.contains($0.operationID)}
        if let last=next.archive.history.last,!next.checkpoints!.contains(where:{$0.operationID==last.id}) {
            next.checkpoints!.append(MeadowCampaignCheckpoint(save:next,operationID:last.id))
        }
        guard let persist else{snapshot=next;return}
        if MeadowCampaignSession.persistInBackground {
            // Check now (a bad save must not replace the good one), encode and write off the main thread.
            try next.validate(fullHistory:false)
            snapshot=next
            MeadowCampaignSaveQueue.shared.schedule(next,persist:persist)
        } else {try persist(next.encoded());snapshot=next}
    }
}
/// Encodes and writes trip saves one at a time off the main thread. A save waiting its turn is replaced by a newer
/// one (only the latest state matters), so a burst of actions costs one write.
final class MeadowCampaignSaveQueue {
    static let shared=MeadowCampaignSaveQueue()
    private let queue=DispatchQueue(label:"meadow.campaign.save",qos:.utility)
    private let lock=NSLock()
    private var pending:(save:MeadowCampaignSave,persist:(Data)throws->Void)?
    private(set) var lastError:Error?
    func schedule(_ save:MeadowCampaignSave,persist:@escaping (Data)throws->Void){
        lock.lock();let idle=pending==nil;pending=(save,persist);lock.unlock()
        if idle{queue.async{[weak self] in self?.drain()}}
    }
    private func drain(){
        lock.lock();let job=pending;pending=nil;lock.unlock()
        guard let job else{return}
        do{let e=JSONEncoder();e.outputFormatting=[.sortedKeys];try job.persist(e.encode(job.save));lastError=nil}
        catch{lastError=error;MeadowCampaignSession.onSaveError?(error)}
    }
    /// Waits until every scheduled save is on disk.
    func flush(){
        queue.sync{}
        lock.lock();let left=pending != nil;lock.unlock()
        if left{queue.sync{drain()}}
    }
}
/// Owns one persistent tabletop engine. Rendering advances a saved road cursor;
/// rules, AP, reveal, loot and encounters commit only at actual node arrival.
public final class MeadowCampaignSession {
    /// The app saves in the background (a long class makes a save take seconds); tests save at once.
    public static var persistInBackground=false
    /// Told when a background save fails (on the save queue).
    public static var onSaveError:((Error)->Void)?
    /// Waits for background saves to reach the disk (before reading the file, switching trips, quitting).
    public static func flushPendingSaves(){MeadowCampaignSaveQueue.shared.flush()}
    public let engine:GameEngine
    /// The course questions are dealt from (set by the app; nil = every question in the trip's bank). Not saved:
    /// the teacher's current course lives in the app, the trip only keeps the questions and the answers.
    public var quizCourse:String?
    /// The current course's questions as the app has them now (a re-imported file replaces older versions).
    public var quizCourseQuestions:[QuizQuestion]?
    private let writer:CampaignWriter
    public var snapshot:MeadowCampaignSave {var s=writer.snapshot;s.archive=engine.archive;if let amount=s.movement?.remaining{s.movement?.remaining=min(amount,movementCapacity)};return s}
    public var travel:MeadowCampaignTravel? {writer.snapshot.travel}
    public var hasPendingTravel:Bool {
        guard let t=travel else{return false}
        return !(t.leg==t.path.count-2 && t.stopDistance.map{t.distance>=$0-0.000001}==true)
    }
    public var isMoving:Bool {travel.map{!$0.paused} ?? false}
    /// Adds questions to the trip's bank mid-trip (appended, so recorded answers keep pointing at their questions).
    /// Roadside finds become quiz spots from then on.
    public func appendQuizBank(_ list:[QuizQuestion])throws {
        guard !list.isEmpty else{return}
        var next=snapshot
        next.quizBank=(next.quizBank ?? [])+list
        try next.validate()
        try writer.write(next)
    }
    /// The teacher corrected a question (a flash card's meaning, its difficulty…): it is changed in place, so every
    /// answer already recorded for it stays with it (and the report shows the corrected text). Same kind and the
    /// same number of graded parts only. Copies of it in the trip's bank and the current course change too.
    /// Records the lesson day (no history entry).
    public func setLessonDay(_ day:String)throws {var next=snapshot;next.lessonDay=day;try writer.write(next)}
    public func replaceQuizQuestion(at index:Int,with question:QuizQuestion)throws {
        var next=snapshot
        guard var bank=next.quizBank,bank.indices.contains(index) else{throw GameError("没有这道题。")}
        let old=bank[index]
        // Recorded picks are option numbers: the kind, the parts and how many options each has must stay (the right
        // option may change; answers already recorded keep the result they had).
        guard question.type==old.type,question.parts.count==old.parts.count,
              zip(question.parts,old.parts).allSatisfy({$0.options.count==$1.options.count}) else{throw GameError("只能修改题目内容，不能改题型、小题数或选项数。")}
        try question.validate()
        for k in bank.indices where bank[k]==old {bank[k]=question}
        next.quizBank=bank
        try next.validate()
        try writer.write(next)
        quizCourseQuestions=quizCourseQuestions?.map{$0==old ? question:$0}
    }
    /// Paused road cursors of the teams that are not selected right now.
    public var parkedTravels:[String:MeadowCampaignTravel] {writer.snapshot.parkedTravels ?? [:]}
    /// The road cursor (active or parked) that currently holds this member.
    public func travel(holding id:String)->MeadowCampaignTravel? {
        if let t=travel,t.actors.contains(id){return t}
        return parkedTravels.values.first{$0.actors.contains(id)}
    }
    public var playerIDs:[String] {engine.state.players.map(\.id)}
    public var completion:MeadowCampaignCompletion? {writer.snapshot.completion}
    public var isCompleted:Bool {completion != nil}
    public var totalEncounterNodes:Int {engine.state.map.nodes.filter{$0.kind == .combat || $0.kind == .boss}.count}
    public var clearedEncounterNodes:Int {engine.state.map.nodes.filter{n in (n.kind == .combat || n.kind == .boss) && !engine.state.units.values.contains{$0.kind == .monster && $0.nodeID==n.id && $0.isAlive}}.count}
    public var completionGoalMet:Bool {
        if totalEncounterNodes>0{return cleared}
        return engine.state.map.nodes.allSatisfy{engine.state.map.revealed.contains($0.id)}
    }
    public var canComplete:Bool {
        guard !isCompleted,travel==nil,parkedTravels.isEmpty,engine.state.battle==nil,completionGoalMet else{return false}
        // Every survivor back at a camp (with team camps, any of them).
        let camps=Set(engine.state.map.nodes.filter{$0.kind == .start}.map(\.id))
        let survivors=engine.state.players.filter(\.isAlive);return !camps.isEmpty && !survivors.isEmpty && survivors.allSatisfy{camps.contains($0.nodeID)}
    }
    public var completionProgress:String {
        if isCompleted{return "行程已结算，可查看结果"}
        if canCompleteDefeat{return "全队倒地"}
        if !completionGoalMet{return totalEncounterNodes>0 ? "清理 \(clearedEncounterNodes)/\(totalEncounterNodes)":"探索 \(engine.state.map.revealed.count)/\(engine.state.map.nodes.count)"}
        return canComplete ? "目标达成 · 可结算":"目标达成 · 回营地"
    }
    public var canCompleteDefeat:Bool {!isCompleted && !isMoving && !engine.state.players.contains(where: \.isAlive)}
    static func makeCompletion(archive:GameArchive,save:MeadowCampaignSave,outcome:String)->MeadowCampaignCompletion {
        let state=archive.state,nodes=state.map.nodes
        let paid=archive.history.flatMap(\.events).filter{$0.kind=="campaignMovementRefilled"}.reduce(0){sum,event in let value=sum.addingReportingOverflow(max(0,event.amount));return value.overflow ? Int.max:value.partialValue}
        let encounters=nodes.filter{$0.kind == .combat || $0.kind == .boss}
        return MeadowCampaignCompletion(id:UUID().uuidString,gameID:state.gameID,outcome:outcome,completedAt:Date(),players:state.players,exploredNodes:state.map.revealed.count,totalNodes:nodes.count,clearedEncounters:encounters.filter{n in !state.units.values.contains{$0.kind == .monster && $0.isAlive && $0.nodeID==n.id}}.count,totalEncounters:encounters.count,collectedRewards:nodes.filter{$0.kind == .reward && $0.rewardCompleted}.count,totalRewards:nodes.filter{$0.kind == .reward}.count,distance:save.movement?.totalDistance ?? 0,movementCoins:paid,historyCount:archive.history.count)
    }
    @discardableResult public func completeCampaign(camera:MeadowCampaignCamera?=nil)throws->MeadowCampaignCompletion {
        if let completion{return completion}
        guard canComplete || canCompleteDefeat else{throw GameError(completionProgress)}
        let before=writer.snapshot
        if canCompleteDefeat,engine.state.battle != nil {
            writer.closingAsDefeat=true;defer{writer.closingAsDefeat=false}
            if let camera{writer.snapshot.camera=camera}
            do{try engine.apply(.finishBattle(winner:"monsters",byScore:false));return writer.snapshot.completion!}
            catch{writer.snapshot=before;throw error}
        }
        var next=snapshot
        next.completion=Self.makeCompletion(archive:engine.archive,save:next,outcome:canCompleteDefeat ? "defeat":"victory")
        if let camera{next.camera=camera};try writer.write(next);return next.completion!
    }
    private func requireOpenCampaign()throws {guard !isCompleted else{throw GameError("本行程已结算，请查看结果或返回设置开始新行程。")}}
    public var cleared:Bool {!engine.state.units.values.contains{$0.kind == .monster && $0.isAlive}}
    /// Journey rules: the tabletop catalog with journey drops. Every common monster drops coins; rare equipment
    /// (shop gear and set pieces) comes from about one common monster in 8-10, and bosses roll double (twice the
    /// rare chance and twice the purse). Combat stats are untouched. Saves keep the catalog they were made with.
    /// Version 3 (current) adds kill score in line with supply caches: 3 for a common monster, 10 for a boss, to
    /// every fighter (personal loot).
    public static func catalog()throws->GameCatalog {
        if let cached=catalogs[3]{return cached}
        let c=try journeyCatalog(version:3);catalogs[3]=c;return c
    }
    /// The catalog of journeys saved before journey drops (still loadable; their drops stay as they were).
    public static func legacyCatalog()throws->GameCatalog {
        if let cached=catalogs[0]{return cached}
        let c=try journeyCatalog(version:0);catalogs[0]=c;return c
    }
    private static var catalogs:[Int:GameCatalog]=[:]
    private static var legacyBaseCatalogs:[Int:GameCatalog]=[:]
    /// 0: tabletop drops; 1: v0.28.0 rich drops (kept so those saves load); 2: journey drops; 3: 2 + kill score 3 / boss 10.
    static func journeyCatalog(version:Int,expanded:Bool=true)throws->GameCatalog {
        var c=try GameCatalog.initial()
        if !expanded {
            // Preserve pre-expansion (v0.26–v0.32.4) catalog shape so existing classroom saves still pass validation.
            c.classes=Array(c.classes.prefix(4))
            c.skills=Array(c.skills.prefix(19))
            c.items=Array(c.items.prefix(18))
            c.sets=Array(c.sets.prefix(2))
            c.monsters=Array(c.monsters.prefix(6))
        }
        if version>=3 {c.rules.personalLoot=true}
        if version>0 {
            for i in c.monsters.indices {
                let health=c.monsters[i].attributes.maximumHealth,boss=c.monsters[i].boss || health>=40
                if version>=3 {c.monsters[i].score=boss ? 10:3}
                c.monsters[i].drops=c.monsters[i].drops.map{drop in
                    var d=drop
                    let isSet=d.itemID.flatMap{id in c.items.first{$0.id==id}?.setID} != nil
                    let isGear=d.itemID.flatMap{id in c.items.first{$0.id==id}?.slot} != nil
                    if version==1 {
                        if d.itemID==nil {d.coins=max(d.coins*3,health+(boss ? 40:0));d.percent=100}
                        else if isSet {d.percent=min(100,d.percent*2)}
                        else {d.percent=min(100,d.percent*3/2)}
                    } else {
                        // Six set pieces at 1% + one shop gear at 4% ≈ 10% per common monster (1 in ~10); bosses double.
                        if d.itemID==nil {d.coins=boss ? health*2:max(10,health);d.percent=100}
                        else if isSet {d.percent=boss ? 2:1}
                        else if isGear {d.percent=boss ? 5:4}
                    }
                    return d
                }
            }
        }
        // Explicit local skins: only ID/name match the existing art.
        var stag=try c.monster("wolf");stag.id="meadowStag";stag.name="林地鹿灵"
        var elder=try c.monster("caveTroll");elder.id="meadowElderStag";elder.name="古树鹿王"
        c.monsters += [stag,elder];try c.validate();return c
    }
    static func isKnownCatalog(_ c:GameCatalog)->Bool {
        for version in 0...3 {
            if catalogs[version]==nil,let made=try? journeyCatalog(version:version,expanded:true){catalogs[version]=made}
            if catalogs[version]==c{return true}
            if legacyBaseCatalogs[version]==nil,let made=try? journeyCatalog(version:version,expanded:false){legacyBaseCatalogs[version]=made}
            if legacyBaseCatalogs[version]==c{return true}
        }
        return false
    }
    public static func new(layout:GeneratedMeadowMap,appearanceID:String="forester",playerClassID:String="spellblade",companionClassID:String="ranger",studentClasses:[String]?=nil,studentNames:[String]?=nil,playerAppearances:[String:PlayerAppearance]?=nil,loadouts:[String:GameUnit]?=nil,difficulty:GameDifficulty = .normal,quizBank:[QuizQuestion]?=nil,studentTeams:[Int]?=nil,className:String?=nil,heirloomItems:[Int:String]?=nil,persist:((Data)throws->Void)?=nil)throws->MeadowCampaignSession {
        let catalog=try self.catalog(),start=layout.map.nodes.first{$0.kind == .start}!.id
        try MeadowPartyConfiguration(playerClassID:playerClassID,companionClassID:companionClassID).validate(catalog:catalog)
        let classes=studentClasses ?? [playerClassID,companionClassID]
        guard (1...6).contains(classes.count),classes.allSatisfy(MeadowPartyConfiguration.classIDs.contains) else{throw GameError("请选择1至6名学生的职业。")}
        var units=[String:GameUnit]()
        // Team camps: one team per camp on the map (a one-camp map keeps the single party).
        let camps=layout.map.nodes.filter{$0.kind == .start}.map(\.id).sorted{$0==start ? true:($1==start ? false:$0<$1)}
        let teamIDs=camps.indices.map{$0==0 ? "party":"team-\($0+1)"}
        let teamNames=camps.count>1 ? Array(["红队","蓝队","绿队"].prefix(camps.count)):["林间小队"]
        for (index,classID) in classes.enumerated() {
            let id="p\(index+1)"
            let team=min(camps.count-1,max(0,studentTeams?[safe:index] ?? (index%camps.count)))
            var u=try GameFactory.player(id:id,name:id.uppercased()+" · "+catalog.playerClass(classID).name,classID:classID,teamID:teamIDs[team],nodeID:camps[team],catalog:catalog)
            if let names=studentNames,names.indices.contains(index),!names[index].trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{u.name=names[index].trimmingCharacters(in:.whitespacesAndNewlines)}
            u.appearance=playerAppearances?[id];try u.appearance?.validate()
            u.inventory=["smallPotion":2,"largePotion":1,"shieldPotion":1,"revivalStone":1]
            if let source=loadouts?[id] {u.equipment=source.equipment;u.inventory=source.inventory}
            if let heirloomID=heirloomItems?[index] {
                let item=try catalog.item(heirloomID)
                guard item.kind == .equipment,let slot=item.slot else {
                    throw GameError("试炼传承仅限装备：\(item.name)")
                }
                // Gear the student already wore in that slot goes to the bag instead of disappearing.
                if let worn=u.equipment[slot],worn != heirloomID {u.inventory[worn,default:0]+=1}
                u.equipment[slot]=heirloomID
            }
            u.health=try GameRules.attributes(u,catalog:catalog).maximumHealth;try GameRules.refill(&u,catalog:catalog);units[id]=u
        }
        for encounter in MeadowEncounterPlanner.plan(layout) {
            for (index,template) in encounter.templates.enumerated() {
                let id="m-\(encounter.nodeID)-\(index+1)"
                var monster=try GameFactory.monster(id:id,templateID:template,nodeID:encounter.nodeID,catalog:catalog)
                let def=try catalog.monster(template)
                monster.baseAttributes=difficulty.monsterAttributes(def.attributes);monster.health=monster.baseAttributes.maximumHealth
                monster.shield=difficulty.scaledShield(def.shield)
                units[id]=monster
            }
        }
        let provisions=try MeadowProvisioning.plan(layout:layout,players:units.values.filter{$0.kind == .player},catalog:catalog)
        for (id,coins) in provisions.startingCoins{units[id]?.coins=coins}
        var map=layout.map
        for i in map.nodes.indices {if let reward=provisions.rewards[map.nodes[i].id]{map.nodes[i].reward=reward}}
        var state=GameState(units:units,teams:zip(teamIDs,teamNames).map{GameTeam(id:$0.0,name:$0.1)},map:map,random:RandomState(seed:layout.configuration.seed ^ 0x43414d504149474e))
        state.pauseReasons=[];state.difficulty=difficulty == .normal ? nil:difficulty
        var save=MeadowCampaignSave(layout:layout,archive:GameArchive(catalog:catalog,state:state,history:[]),appearanceID:appearanceID)
        let trimmedClass=className?.trimmingCharacters(in:.whitespacesAndNewlines)
        save.className=(trimmedClass?.isEmpty ?? true) ? nil:trimmedClass
        save.quizBank=(quizBank?.isEmpty ?? true) ? nil:quizBank
        let session=try MeadowCampaignSession(save:save,persist:persist);try session.checkpoint();return session
    }
    public init(save:MeadowCampaignSave,persist:((Data)throws->Void)?=nil)throws {
        var restored=save
        if let movement=restored.movement,(movement.scale ?? 150) != MeadowMovementRules.distancePerMaximumAP {
            restored.movement?.remaining=movement.remaining*MeadowMovementRules.distancePerMaximumAP/(movement.scale ?? 150)
            restored.movement?.scale=MeadowMovementRules.distancePerMaximumAP
        }
        try restored.validate();restored.travel?.paused=true
        if restored.movement==nil{restored.movement=MeadowCampaignMovement(remaining:MeadowMovementRules.capacity(restored.archive))}
        restored.archive.state.pauseReasons.remove(.background)
        let writer=CampaignWriter(restored,persist:persist);self.writer=writer
        engine=try GameEngine(catalog:restored.archive.catalog,state:restored.archive.state,history:restored.archive.history,persist:{archive in
            if writer.snapshot.completion != nil {
                let old=writer.snapshot.archive
                guard archive.state.units==old.state.units,archive.state.map==old.state.map,archive.history==old.history,archive.state.battle==nil,archive.state.phase == .exploration else{throw GameError("已结算行程只供查看。")}
            }
            var next=writer.snapshot;next.archive=archive
            let limit=next.movementLimit
            if next.completion==nil,let remaining=next.movement?.remaining{next.movement?.remaining=min(remaining,limit)}
            if writer.closingAsDefeat{next.travel=nil;next.parkedTravels=nil;next.completion=MeadowCampaignSession.makeCompletion(archive:archive,save:next,outcome:"defeat")}
            try writer.write(next)
        })
    }
    public func point(at nodeID:Int)->MeadowWorldPoint {let n=writer.snapshot.layout.map.nodes.first{$0.id==nodeID}!;return .init(n.x*1280,n.y*writer.snapshot.layout.coordinateHeight)}
    public func position(of id:String)->MeadowWorldPoint {
        guard let u=engine.state.units[id] else{return writer.snapshot.layout.spawn}
        guard let t=travel(holding:id),let p=MeadowCampaignSave.road(writer.snapshot.layout,from:t.path[t.leg],to:t.path[t.leg+1]) else{return point(at:u.nodeID)}
        var d=t.distance
        for (a,b) in zip(p,p.dropFirst()) {let l=hypot(b.x-a.x,b.y-a.y);if d<=l,l>0{return .init(a.x+(b.x-a.x)*d/l,a.y+(b.y-a.y)*d/l)};d-=l}
        return p.last!
    }
    public var heading:MeadowWorldPoint {
        guard let t=travel,let p=MeadowCampaignSave.road(writer.snapshot.layout,from:t.path[t.leg],to:t.path[t.leg+1]) else{return .init(0,0)}
        var d=t.distance
        for (a,b) in zip(p,p.dropFirst()) {let l=hypot(b.x-a.x,b.y-a.y);if d<=l{return .init(b.x-a.x,b.y-a.y)};d-=l}
        return .init(0,0)
    }
    public var movementCapacity:Double {MeadowMovementRules.capacity(engine.archive,team:engine.state.units[selectedPlayerID]?.teamID)}
    public var movementRemaining:Double {min(writer.snapshot.movement?.remaining ?? movementCapacity,movementCapacity)}
    public var movementRefillCost:Int {movementRemaining+0.000001<movementCapacity ? MeadowMovementRules.refillPrice:0}
    public var travelingMembers:[GameUnit] {engine.state.players.filter{$0.teamID==engine.state.units[selectedPlayerID]?.teamID}}
    public var partyCoins:Int {travelingMembers.reduce(0){$0+$1.coins}}
    /// A refill is all or nothing: the whole price, or no purchase.
    public var movementPurchaseCoins:Int {movementRefillCost>0 && partyCoins>=movementRefillCost ? movementRefillCost:0}
    public var movementPurchaseDistance:Double {movementPurchaseCoins>0 ? max(0,movementCapacity-movementRemaining):0}
    /// Remaining / full bar of one team (the selected team reads the live bar, others their parked balance).
    public func movement(team:String?)->(remaining:Double,capacity:Double) {
        let key=team ?? "party",cap=MeadowMovementRules.capacity(engine.archive,team:team)
        if key==writer.snapshot.movementTeam {return (movementRemaining,movementCapacity)}
        return (min(cap,writer.snapshot.movementBalances?[key] ?? cap),cap)
    }
    /// Teacher grant from the picture-book bar: coins to each chosen player, and `steps` of movement to each of their
    /// teams' bars (capped at a full bar). One undoable operation.
    @discardableResult public func grantSupplies(actors:[String],movementSteps:Int,coins:Int,score:Int=0)throws->OperationReceipt {
        try requireOpenCampaign()
        guard movementSteps>=0,coins>=0,score>=0,movementSteps>0 || coins>0 || score>0,!actors.isEmpty else{throw GameError("请选择发放对象和数量。")}
        let before=writer.snapshot
        if movementSteps>0 {
            let teams=Set(actors.compactMap{engine.state.units[$0]}.map{$0.teamID ?? "party"})
            let add=Double(movementSteps)*MeadowMovementRules.distancePerStep
            for key in teams {
                let current=movement(team:key == "party" ? nil:key)
                let value=min(current.capacity,current.remaining+add)
                if key==writer.snapshot.movementTeam {writer.snapshot.movement?.remaining=value}
                else {if writer.snapshot.movementBalances==nil{writer.snapshot.movementBalances=[:]};writer.snapshot.movementBalances?[key]=value}
            }
        }
        do{return try engine.apply(score>0 ? .grantPlayerRewards(actors:actors,movement:movementSteps,coins:coins,score:score):.grantPlayerSupplies(actors:actors,movement:movementSteps,coins:coins))}
        catch{writer.snapshot=before;throw error}
    }
    /// Records a quiz answer; `steps` of movement go to the student's team bar with it (put back if it fails).
    func applyQuizRecord(_ record:QuizRecord,steps:Int,id:String)throws {
        let before=writer.snapshot
        addMovementSteps(steps,to:record.attempt.player)
        do{try engine.apply(.recordCampaignQuiz(record),id:id)}
        catch{writer.snapshot=before;throw error}
    }
    /// Adds movement steps to the bar of the member's team (capped at a full bar), outside any engine operation (a
    /// right quiz answer).
    func addMovementSteps(_ steps:Int,to actor:String){
        guard steps>0,let unit=engine.state.units[actor] else{return}
        let key=unit.teamID ?? "party"
        let current=movement(team:key == "party" ? nil:key)
        let value=min(current.capacity,current.remaining+Double(steps)*MeadowMovementRules.distancePerStep)
        if key==writer.snapshot.movementTeam {writer.snapshot.movement?.remaining=value}
        else {if writer.snapshot.movementBalances==nil{writer.snapshot.movementBalances=[:]};writer.snapshot.movementBalances?[key]=value}
    }
    /// Undo of a supplies grant: the engine op is reverted, and the movement it added is taken back off each team.
    public func undoSuppliesGrant()throws {
        guard let entry=engine.history.last else{throw GameError("最近操作不是发放。")}
        let actors:[String],steps:Int
        switch entry.command {
        case .grantPlayerSupplies(let a,let m,_):actors=a;steps=m
        case .grantPlayerRewards(let a,let m,_,_):actors=a;steps=m
        default:throw GameError("最近操作不是发放。")
        }
        let before=writer.snapshot
        let teams=Set(actors.compactMap{engine.state.units[$0]}.map{$0.teamID ?? "party"})
        let take=Double(steps)*MeadowMovementRules.distancePerStep
        for key in teams where steps>0 {
            let current=movement(team:key == "party" ? nil:key),value=max(0,current.remaining-take)
            if key==writer.snapshot.movementTeam {writer.snapshot.movement?.remaining=value}else{writer.snapshot.movementBalances?[key]=value}
        }
        do{_ = try engine.undoPreservingPresentationPause()}catch{writer.snapshot=before;throw error}
    }
    public func routeDistance(_ path:[Int])->Double {
        guard path.count>1 else{return 0}
        return zip(path,path.dropFirst()).reduce(0){sum,edge in sum+(MeadowCampaignSave.road(writer.snapshot.layout,from:edge.0,to:edge.1).map(MeadowCampaignSave.length) ?? 0)}
    }
    public var selectedPlayerID:String {writer.snapshot.selectedPlayerID ?? "p1"}
    public func selectPlayer(_ id:String)throws {
        guard playerIDs.contains(id),let target=engine.state.units[id] else{throw GameError("成员不存在。")}
        var next=snapshot
        let oldKey=next.movementTeam,newKey=target.teamID ?? "party"
        if oldKey==newKey {
            // Same team: only the operator changes; road members must stay together.
            if let t=travel,!t.actors.contains(id){throw GameError("该成员不在当前道路行程中，请先让队伍抵达地点。")}
            next.selectedPlayerID=id;try writer.write(next);return
        }
        if let t=travel {
            guard t.paused else{throw GameError("请先暂停当前队伍的移动，再切换到其他队伍。")}
            var parked=next.parkedTravels ?? [:];parked[oldKey]=t;next.parkedTravels=parked;next.travel=nil
        }
        if next.movementBalances==nil{next.movementBalances=[oldKey:movementRemaining]}
        next.movementBalances?[oldKey]=movementRemaining
        next.selectedPlayerID=id
        if var resumed=next.parkedTravels?.removeValue(forKey:newKey) {
            let alive=resumed.actors.filter{engine.state.units[$0]?.isAlive==true}
            if !alive.isEmpty {resumed=MeadowCampaignTravel(id:resumed.id,actors:alive,path:resumed.path,leg:resumed.leg,distance:resumed.distance,paused:true,stopDistance:resumed.stopDistance);next.travel=resumed}
        }
        if next.parkedTravels?.isEmpty==true{next.parkedTravels=nil}
        let amount=min(next.movementBalances?[newKey] ?? next.movementLimit,next.movementLimit)
        next.movement?.remaining=amount
        try writer.write(next)
    }
    /// How far (map units; the map is 1280 wide) from a place a tap or road point still means "go to that place".
    public static let nodeSnapRadius=60.0
    func plannedTravel(node:Int?,point:MeadowWorldPoint?,actor:String,requireMovement:Bool=true)throws->(MeadowCampaignTravel,Double) {
        try requireOpenCampaign()
        guard engine.state.battle==nil,engine.state.phase == .exploration,let unit=engine.state.units[actor],unit.isAlive else{throw GameError("请先结束战斗并选择存活成员。")}
        guard !requireMovement || movementRemaining>0.000001 else{throw GameError("移动条已耗尽，请先补充移动。")}
        let actors=travel?.actors ?? engine.state.players.filter{$0.isAlive && $0.nodeID==unit.nodeID && $0.teamID==unit.teamID}.map(\.id)
        guard actors.contains(actor) else{throw GameError("请选择当前同行成员。")}
        var goals=[(Int,Int?,Double)]()
        // A point close to a place counts as that place (so its event is offered on arrival), not a spot on the road beside it.
        // Not the place the team stands on or just left: a tap there means stopping on the road a little way out.
        let here=travel.map{$0.path[$0.leg]} ?? unit.nodeID
        let snapped=point.flatMap{p in snapshot.layout.map.nodes.filter{$0.id != here}.map{($0.id,hypot($0.x*1280-p.x,$0.y*snapshot.layout.coordinateHeight-p.y))}
            .filter{$0.1<=Self.nodeSnapRadius}.min{$0.1<$1.1}?.0}
        if let node=node ?? snapped {goals=[(node,nil,0)]}
        else if let point {
            var best:(Int,Int,Double,Double)?,error=Double.infinity
            for road in snapshot.layout.roads {
                var distance=0.0
                for (a,b) in zip(road.points,road.points.dropFirst()) {
                    let dx=b.x-a.x,dy=b.y-a.y,length=hypot(dx,dy),square=dx*dx+dy*dy
                    let u=square>0 ? max(0,min(1,((point.x-a.x)*dx+(point.y-a.y)*dy)/square)):0
                    let e=hypot(point.x-a.x-u*dx,point.y-a.y-u*dy)
                    if e<error {error=e;best=(road.from,road.to,distance+u*length,MeadowCampaignSave.length(road.points))}
                    distance+=length
                }
            }
            guard let hit=best,error<=48 else{throw GameError("请点击道路或建筑。")}
            if hit.2<0.000001{goals=[(hit.0,nil,0)]}
            else if hit.3-hit.2<0.000001{goals=[(hit.1,nil,0)]}
            else{goals=[(hit.0,hit.1,hit.2),(hit.1,hit.0,hit.3-hit.2)]}
        }
        var starts=[([Int],Double,Double)]()
        if let t=travel {
            let a=t.path[t.leg],b=t.path[t.leg+1],length=routeDistance([a,b])
            starts=[([a,b],t.distance,length-t.distance),([b,a],length-t.distance,t.distance)]
            // Direct retargeting on the same edge never visits an endpoint.
            for (a,b,d) in goals where b != nil {
                if Set([a,b!])==Set([t.path[t.leg],t.path[t.leg+1]]) {
                    let current=a==t.path[t.leg] ? t.distance:length-t.distance
                    if d>=current {
                        var direct=MeadowCampaignTravel(id:UUID().uuidString,actors:actors,path:[a,b!]);direct.distance=current;direct.stopDistance=d
                        return (direct,d-current)
                    }else{
                        var direct=MeadowCampaignTravel(id:UUID().uuidString,actors:actors,path:[b!,a]);direct.distance=length-current;direct.stopDistance=length-d
                        return (direct,current-d)
                    }
                }
            }
        }else{starts=[([unit.nodeID],0,0)]}
        var chosen:(MeadowCampaignTravel,Double)?
        for (prefix,initial,firstCost) in starts {
            for (end,other,lastCost) in goals {
                guard let route=engine.state.map.shortestPath(from:prefix.last!,to:end) else{continue}
                var path=prefix+route.dropFirst()
                if let other{path.append(other)}
                guard path.count>=2 else{continue}
                let cost=firstCost+routeDistance(route)+lastCost
                if chosen==nil || cost<chosen!.1 {
                    var t=MeadowCampaignTravel(id:UUID().uuidString,actors:actors,path:path);t.distance=initial;t.stopDistance=other==nil ? nil:lastCost
                    chosen=(t,cost)
                }
            }
        }
        guard let chosen else{throw GameError("已在此处，请选择新的目的地。")};return chosen
    }
    public func preview(to node:Int,actor:String="p1")->ActionPreview {
        do{let(t,cost)=try plannedTravel(node:node,point:nil,actor:actor);return .init(allowed:true,cost:Int(ceil(cost)),message:"路程约\(Int(ceil(cost))) · 移动剩余\(Int(movementRemaining))",path:t.path)}
        catch{return .init(allowed:false,message:error.localizedDescription)}
    }
    @discardableResult public func beginTravel(to node:Int,actor:String="p1")throws->ActionPreview {
        let(t,cost)=try plannedTravel(node:node,point:nil,actor:actor);var next=snapshot;next.travel=t;try writer.write(next)
        return .init(allowed:true,cost:Int(ceil(cost)),message:"前往地点，路程约\(Int(ceil(cost)))",path:t.path)
    }
    @discardableResult public func beginTravel(toRoadPoint point:MeadowWorldPoint,actor:String="p1")throws->ActionPreview {
        let(t,cost)=try plannedTravel(node:nil,point:point,actor:actor);var next=snapshot;next.travel=t;try writer.write(next)
        return .init(allowed:true,cost:Int(ceil(cost)),message:"前往道路选点，路程约\(Int(ceil(cost)))",path:t.path)
    }
    /// Advances the saved road cursor and debits the same world-space distance.
    /// Only arrivals and exhaustion checkpoint to disk; partial frames remain in
    /// the live snapshot and are checkpointed on background/save.
    @discardableResult public func advanceTravel(distance:Double)throws->[OperationReceipt] {
        guard distance.isFinite,distance>=0 else{throw GameError("移动距离无效。")}
        var remainder=distance,receipts=[OperationReceipt]()
        while remainder>0,let t=travel,!t.paused {
            guard let p=MeadowCampaignSave.road(writer.snapshot.layout,from:t.path[t.leg],to:t.path[t.leg+1]) else{throw GameError("道路不存在。")}
            let before=writer.snapshot,last=t.leg==t.path.count-2
            let endpoint=last ? (t.stopDistance ?? MeadowCampaignSave.length(p)):MeadowCampaignSave.length(p)
            let needed=max(0,endpoint-t.distance)
            let available=movementRemaining
            let step=min(remainder,needed,available),remainingAfterStep=max(0,available-min(remainder,needed,available))
            writer.snapshot.movement?.remaining=remainingAfterStep
            writer.snapshot.movement?.totalDistance+=step
            remainder=max(0,remainder-step)
            do {
                if step+0.00000001>=needed && last && t.stopDistance != nil {
                    writer.snapshot.travel?.distance=endpoint;writer.snapshot.travel?.paused=true;try writer.write(snapshot);break
                }else if step+0.00000001>=needed {
                    let nextLeg=t.leg+1
                    if nextLeg==t.path.count-1 {writer.snapshot.travel=nil}
                    else {writer.snapshot.travel?.leg=nextLeg;writer.snapshot.travel?.distance=0}
                    // The bar ran out right at a node: the move ends there (no half-finished route waits for a refill).
                    if movementRemaining<=0.000001,writer.snapshot.travel != nil{writer.snapshot.travel=nil;lastTravelCut = .init(node:t.path[nextLeg],destination:t.path.last)}
                    let receipt=try engine.apply(.campaignMove(actors:t.actors,node:t.path[nextLeg]),id:t.id+"/"+String(nextLeg));receipts.append(receipt)
                }else{
                    writer.snapshot.travel?.distance+=step
                    if movementRemaining<=0.000001 {
                        // Ran out on the road: the walk stops at this spot as a reached road point, as far as the bar went.
                        let at=t.distance+step
                        if at<=0.000001 {writer.snapshot.travel=nil;lastTravelCut = .init(node:t.path[t.leg],destination:t.path.last)}
                        else {
                            writer.snapshot.travel=MeadowCampaignTravel(id:t.id,actors:t.actors,path:[t.path[t.leg],t.path[t.leg+1]],leg:0,distance:at,paused:true,stopDistance:at)
                            lastTravelCut = .init(node:nil,destination:t.stopDistance==nil || !last ? t.path.last:nil)
                        }
                        try writer.write(snapshot)
                    }
                }
                if movementRemaining<=0.000001{break}
            }catch{writer.snapshot=before;writer.snapshot.travel?.paused=true;throw error}
            if step<=0.00000001{break}
        }
        return receipts
    }
    /// Set when advanceTravel ended a move because the bar ran out (at a node or on the road); the scene reads and clears it.
    public var lastTravelCut:MeadowTravelCut?
    public func setPaused(_ paused:Bool)throws {
        if !paused,let t=travel,t.leg==t.path.count-2,let stop=t.stopDistance,t.distance>=stop-0.000001{throw GameError("已到达道路选点，请点击新的目的地。")}
        if !paused,travel != nil,movementRemaining<=0.000001{throw GameError("移动条已耗尽，请补充移动。")}
        var next=snapshot;next.travel?.paused=paused;try writer.write(next)
    }
    @discardableResult public func refillMovement(usingCoins:Bool)throws->OperationReceipt? {
        try requireOpenCampaign()
        guard engine.state.phase == .exploration,engine.state.battle==nil,!isMoving else{throw GameError("请先暂停移动并结束战斗。")}
        guard movementRemaining+0.000001<movementCapacity else{return nil}
        let before=writer.snapshot,cost=usingCoins ? movementPurchaseCoins:0
        guard !usingCoins || cost>0 else{throw GameError("金币不足，请领取补给、击败怪物或手动补充移动。")}
        let newRemaining=usingCoins ? movementRemaining+movementPurchaseDistance:movementCapacity
        writer.snapshot.movement?.remaining=newRemaining
        if usingCoins{writer.snapshot.movement?.purchasedRefills+=1}else{writer.snapshot.movement?.manualRefills+=1}
        do{return try engine.apply(.refillCampaignMovement(actors:travelingMembers.map(\.id),coins:cost,manual:!usingCoins))}
        catch{writer.snapshot=before;throw error}
    }
    @discardableResult public func interactCurrentNode(actor:String="p1")throws->OperationReceipt {
        try requireOpenCampaign()
        guard travel==nil,engine.state.battle==nil,let unit=engine.state.units[actor],unit.isAlive else{throw GameError("请先抵达地点并结束战斗。")}
        let actors=engine.state.players.filter{$0.isAlive && $0.nodeID==unit.nodeID && $0.teamID==unit.teamID}.map(\.id)
        return try engine.apply(.interactCampaignNode(actors:actors))
    }
    public func pauseAfterFailure(){writer.snapshot.travel?.paused=true}
    public func checkpoint(camera:MeadowCampaignCamera?=nil,pauseTravel:Bool=false)throws {var next=snapshot;if let camera{next.camera=camera};if pauseTravel{next.travel?.paused=true};try writer.write(next)}
    public func suspendAndCheckpoint(camera:MeadowCampaignCamera)throws {
        do{try checkpoint(camera:camera,pauseTravel:true)}catch{pauseAfterFailure();throw error}
    }
    public func refillExploration()throws {_ = try refillMovement(usingCoins:false)}
    @discardableResult public func configureEncounter(node:Int,templates:[String])throws->OperationReceipt {
        try requireOpenCampaign()
        guard !isMoving,engine.state.battle==nil else{throw GameError("请先停下移动并结束当前战斗，再编辑地点。")}
        return try engine.apply(.configureNodeEncounter(node:node,monsterTemplates:templates))
    }
    @discardableResult public func configureReward(node:Int,reward:NodeReward)throws->OperationReceipt {
        try requireOpenCampaign()
        guard !isMoving,engine.state.battle==nil else{throw GameError("请先停下移动并结束当前战斗，再编辑地点。")}
        return try engine.apply(.configureNodeReward(node:node,reward:reward))
    }
    @discardableResult public func resetReward(node:Int)throws->OperationReceipt {
        try requireOpenCampaign()
        guard !isMoving,engine.state.battle==nil else{throw GameError("请先停下移动并结束当前战斗，再编辑地点。")}
        return try engine.apply(.resetNodeReward(node:node))
    }
    public var difficulty:GameDifficulty {engine.state.effectiveDifficulty}
    /// Everyone fell in a fight: end it and stand everyone back up on the map with 1 health (the journey goes on).
    public var mustRetreat:Bool {guard !isCompleted,let b=engine.state.battle,b.kind == .pve else{return false};return !engine.state.players.contains{$0.isAlive && b.queue.contains($0.id)}}
    @discardableResult public func retreatAfterWipe()throws->OperationReceipt {
        try requireOpenCampaign()
        guard mustRetreat else{throw GameError("只有全队倒地时才能撤回地图。")}
        return try engine.apply(.retreatAfterDefeat)
    }
    /// Teammates who can receive a gift from `actor` (same team, any health).
    public func teammates(of actor:String)->[GameUnit] {
        guard let u=engine.state.units[actor] else{return []}
        return engine.state.players.filter{$0.id != actor && $0.teamID==u.teamID}
    }
    /// A gift inside the pack: coins and/or pack items from one teammate to another (never worn gear).
    @discardableResult public func give(from:String,to:String,coins:Int=0,item:String?=nil,count:Int=0)throws->OperationReceipt {
        try requireOpenCampaign()
        return try engine.apply(.givePlayerResource(from:from,to:to,coins:coins,item:item,count:count))
    }
    /// The teacher may leave a monster fight at any time: the fight ends with no winner and no drops, the heroes keep
    /// their health, and the monsters stay where they are (with their wounds) for a later attempt.
    public var canLeaveBattle:Bool {guard !isCompleted,let b=engine.state.battle,b.kind == .pve || b.duel == true else{return false};return engine.state.players.contains{$0.isAlive && b.queue.contains($0.id)}}
    /// Another team standing (alive) on the same node as `actor`'s team that has not duelled this team yet.
    public func duelOpponent(actor:String)->String? {
        guard !isCompleted,engine.state.battle==nil,engine.state.phase == .exploration,let u=engine.state.units[actor],u.isAlive,let mine=u.teamID,
              travel(holding:actor)==nil else{return nil}
        let used=Set(engine.state.pvpPairs ?? [])
        return engine.state.players.filter{$0.isAlive && $0.nodeID==u.nodeID && $0.teamID != nil && $0.teamID != mine && travel(holding:$0.id)==nil}
            .compactMap(\.teamID).sorted().first{!used.contains([mine,$0].sorted().joined(separator:"|"))}
    }
    /// Mid-trip: `id` joins `team` and stands (or walks) where that team is - also while either team is out on a road.
    @discardableResult public func movePlayer(_ id:String,toTeam team:String)throws->OperationReceipt {
        try requireOpenCampaign()
        guard engine.state.battle==nil else{throw GameError("请先结束战斗再换队。")}
        guard let unit=engine.state.units[id],unit.kind == .player else{throw GameError("成员不存在。")}
        // The operator moves with the team bar: switch to someone else first so each team keeps its own movement bar.
        if selectedPlayerID==id,let other=engine.state.players.first(where:{$0.id != id && $0.teamID==team}) ?? engine.state.players.first(where:{$0.id != id}) {try selectPlayer(other.id)}
        // Roads never block a switch: the player steps off the old team's road and, when the new team is out on one,
        // walks along with it from the leg it is on (the engine puts them on that leg's start node).
        let mates=Set(engine.state.players.filter{$0.id != id && $0.teamID==team}.map(\.id))
        return try applyChangingRoads(.movePlayerToTeam(unit:id,team:team)){next in
            Self.dropFromRoads(id,&next)
            if let t=next.travel,!mates.isDisjoint(with:t.actors) {next.travel=Self.joining(id,t)}
            else if let key=next.parkedTravels?.first(where:{!mates.isDisjoint(with:$0.value.actors)})?.key,let t=next.parkedTravels?[key] {next.parkedTravels?[key]=Self.joining(id,t)}
        }
    }
    /// Mid-trip: `id` leaves the game (not during a battle, not while their team is on a road; one student stays).
    @discardableResult public func removePlayer(_ id:String)throws->OperationReceipt {
        try requireOpenCampaign()
        guard engine.state.battle==nil else{throw GameError("请先结束战斗再删除玩家。")}
        guard let unit=engine.state.units[id],unit.kind == .player else{throw GameError("成员不存在。")}
        guard travel(holding:id)==nil else{throw GameError("这名玩家的队伍还在路上，请先让队伍抵达地点。")}
        if selectedPlayerID==id {
            guard let other=engine.state.players.first(where:{$0.id != id && $0.teamID==unit.teamID && $0.isAlive}) ?? engine.state.players.first(where:{$0.id != id}) else{throw GameError("至少要保留一名学生。")}
            try selectPlayer(other.id)
        }
        return try engine.apply(.removePlayer(unit:id))
    }
    public func teamName(_ id:String)->String {engine.state.teams.first{$0.id==id}?.name ?? id}
    /// The first free student seat (p1–p6), nil when six students already play.
    public var freeStudentSeat:String? {(1...6).map{"p\($0)"}.first{engine.state.units[$0]==nil}}
    /// Someone comes on at any time on `team`'s side (see `GameCommand.playerEnter`): the teacher's hero (`host`) or a
    /// student in the first free seat. Outside battle they stand with that team; when the team is out on a road they
    /// walk along from the leg it is on. Returns the seat.
    @discardableResult public func enter(host:Bool,name:String,classID:String,team:String,appearance:PlayerAppearance?,loadout:Equipment=Equipment())throws->String {
        try requireOpenCampaign()
        guard let id=host ? "p7":freeStudentSeat else{throw GameError("学生最多6名。")}
        let mates=engine.state.players.filter{$0.teamID==team}
        let road=engine.state.battle==nil ? mates.lazy.compactMap{self.travel(holding:$0.id)}.first:nil
        let node=road.map{$0.path[$0.leg]} ?? (mates.first(where:\.isAlive) ?? mates.first)?.nodeID ?? engine.state.units[selectedPlayerID]?.nodeID ?? engine.state.map.nodes[0].id
        _=try applyChangingRoads(.playerEnter(unit:id,name:name,classID:classID,team:team,node:node,appearance:appearance,loadout:loadout)){next in
            guard let road else{return}
            if next.travel?.id==road.id {next.travel=Self.joining(id,road)}
            else if let key=next.parkedTravels?.first(where:{$0.value.id==road.id})?.key {next.parkedTravels?[key]=Self.joining(id,road)}
        }
        return id
    }
    /// `id` leaves at any time, also mid-battle (not on their own turn; one student stays). The operator moves first.
    @discardableResult public func leave(_ id:String)throws->OperationReceipt {
        try requireOpenCampaign()
        guard let gone=engine.state.units[id],gone.kind == .player else{throw GameError("成员不存在。")}
        if selectedPlayerID==id,let other=engine.state.players.first(where:{$0.id != id && $0.teamID==gone.teamID && $0.isAlive}) ?? engine.state.players.first(where:{$0.id != id}) {
            if let t=travel,t.actors.contains(id),!t.actors.contains(other.id),!t.paused {var next=snapshot;next.travel?.paused=true;try writer.write(next)}
            try selectPlayer(other.id)
        }
        // Off every road first, so the one save the command writes never names someone who is gone.
        return try applyChangingRoads(.playerLeave(unit:id)){Self.dropFromRoads(id,&$0)}
    }
    /// Runs a command that changes who walks on which road. The road records are edited first (and put back if the
    /// command fails), so the save the command writes already matches: a record naming a player who left, or a player
    /// now on another team, would be refused and the whole command rolled back.
    private func applyChangingRoads(_ command:GameCommand,_ edit:(inout MeadowCampaignSave)->Void)throws->OperationReceipt {
        let before=writer.snapshot
        edit(&writer.snapshot)
        if writer.snapshot.parkedTravels?.isEmpty==true {writer.snapshot.parkedTravels=nil}
        do{return try engine.apply(command)}catch{writer.snapshot=before;throw error}
    }
    private static func joining(_ id:String,_ t:MeadowCampaignTravel)->MeadowCampaignTravel {
        MeadowCampaignTravel(id:t.id,actors:t.actors+[id],path:t.path,leg:t.leg,distance:t.distance,paused:t.paused,stopDistance:t.stopDistance)
    }
    private static func dropFromRoads(_ id:String,_ save:inout MeadowCampaignSave) {
        func without(_ t:MeadowCampaignTravel)->MeadowCampaignTravel? {
            let rest=t.actors.filter{$0 != id}
            return rest.isEmpty ? nil:MeadowCampaignTravel(id:t.id,actors:rest,path:t.path,leg:t.leg,distance:t.distance,paused:t.paused,stopDistance:t.stopDistance)
        }
        if let t=save.travel,t.actors.contains(id) {save.travel=without(t)}
        for (key,t) in save.parkedTravels ?? [:] where t.actors.contains(id) {save.parkedTravels?[key]=without(t)}
    }
    @discardableResult public func startDuel(actor:String)throws->OperationReceipt {
        try requireOpenCampaign()
        guard let opponent=duelOpponent(actor:actor),let u=engine.state.units[actor],let mine=u.teamID else{throw GameError("这里没有可以对战的队伍（每两队只能对战一次）。")}
        return try engine.apply(.startCampaignDuel(node:u.nodeID,teams:[mine,opponent]))
    }
    /// GM: every pair of teams may duel again.
    @discardableResult public func resetDuelLimits()throws->OperationReceipt {
        try requireOpenCampaign()
        return try engine.apply(.resetDuelLimits)
    }
    @discardableResult public func leaveBattle()throws->OperationReceipt {
        try requireOpenCampaign()
        guard canLeaveBattle else{throw GameError("当前没有可以撤离的战斗。")}
        return try engine.apply(.finishBattle(winner:nil,byScore:false))
    }
    /// Teacher switch: rescales every monster (health share kept) and new encounters follow it. Outside battle only.
    @discardableResult public func setDifficulty(_ level:GameDifficulty)throws->OperationReceipt? {
        try requireOpenCampaign()
        guard engine.state.battle==nil else{throw GameError("请在战斗外调整难度。")}
        guard level != difficulty else{return nil}
        return try engine.apply(.setDifficulty(level))
    }
    public var canManageInventory:Bool {!isCompleted && !isMoving && engine.state.battle==nil && engine.state.phase == .exploration}
    private func requireInventoryAccess()throws {
        guard canManageInventory else{throw GameError("请先暂停移动并结束战斗，再管理行囊。")}
    }
    public var inventoryActionRefillNeeded:Bool {
        canManageInventory && engine.state.players.contains{unit in
            unit.isAlive && unit.ap < ((try? GameRules.attributes(unit,catalog:engine.catalog).baseAP) ?? 0)
        }
    }
    /// Restore the original manual exploration-AP operation, separately from
    /// the map's movement refill. Never resets HP, skill uses or inventories.
    @discardableResult public func refillInventoryActions()throws->OperationReceipt? {
        try requireInventoryAccess()
        guard inventoryActionRefillNeeded else{return nil}
        return try engine.apply(.refillExploration)
    }
    public func candidateEquipment(actor:String,slot:ItemSlot,item:String?)throws->GameUnit {
        try requireInventoryAccess()
        guard let unit=engine.state.units[actor],unit.kind == .player else{throw GameError("请选择队伍成员。")}
        if unit.equipment[slot]==item{return unit}
        let clone=try GameEngine(catalog:engine.catalog,state:engine.state)
        try clone.apply(.equip(unit:actor,slot:slot,item:item))
        return clone.state.units[actor]!
    }
    @discardableResult public func equipInventory(actor:String,slot:ItemSlot,item:String?)throws->OperationReceipt? {
        _=try candidateEquipment(actor:actor,slot:slot,item:item)
        guard engine.state.units[actor]?.equipment[slot] != item else{return nil}
        return try engine.apply(.equip(unit:actor,slot:slot,item:item))
    }
    public func inventoryItemCommand(actor:String,item:String,target:String)throws->GameCommand {
        try requireInventoryAccess()
        let definition=try engine.catalog.item(item)
        guard definition.slot==nil else{throw GameError("装备请使用装备操作。")}
        guard let recipient=engine.state.units[target],recipient.kind == .player else{throw GameError("请选择队伍成员。")}
        if definition.kind != .revivalStone {
            let stats=try GameRules.attributes(recipient,catalog:engine.catalog)
            guard (definition.heal>0 && recipient.health<stats.maximumHealth) || definition.shield>recipient.shield else{throw GameError("目标无需恢复，或已有相同及更强护盾。")}
        }
        return definition.kind == .revivalStone ? .rescue(actor:actor,target:target):.useItem(actor:actor,item:item,target:target)
    }
    @discardableResult public func useInventory(actor:String,item:String,target:String)throws->OperationReceipt {
        let command=try inventoryItemCommand(actor:actor,item:item,target:target)
        // A teammate revived while the team is stopped on a road walks on with it.
        if case .rescue=command {
            return try applyChangingRoads(command){next in
                if let t=next.travel,t.actors.contains(actor),!t.actors.contains(target) {next.travel=Self.joining(target,t)}
                for (key,t) in next.parkedTravels ?? [:] where t.actors.contains(actor) && !t.actors.contains(target) {next.parkedTravels?[key]=Self.joining(target,t)}
            }
        }
        return try engine.apply(command)
    }

}

extension Array {
    subscript(safe index:Int)->Element? {indices.contains(index) ? self[index]:nil}
}

/// Where the trip stood when a run of answers began (a timed challenge): the history position and every team's
/// movement bar, so the whole run can be taken back, or given to another student, in one go.
public struct QuizRunMark:Equatable {
    public let historyCount:Int
    let movement:MeadowCampaignMovement?
    let balances:[String:Double]?
}
extension MeadowCampaignSession {
    public func quizRunMark()->QuizRunMark {
        let s=writer.snapshot
        return QuizRunMark(historyCount:engine.history.count,movement:s.movement,balances:s.movementBalances)
    }
    /// Whether the run's answers (operation ids, in order) are still the newest operations of the trip, so they can
    /// be taken back as a whole (nothing else was done after them).
    public func canUndoQuizRun(_ mark:QuizRunMark,ids:[String])->Bool {
        !ids.isEmpty && engine.history.count==mark.historyCount+ids.count && engine.history.suffix(ids.count).map(\.id)==ids
    }
    /// Takes back every answer of the run: their records, coins, points and the movement steps they gave.
    @discardableResult public func undoQuizRun(_ mark:QuizRunMark,ids:[String])throws->[QuizAttempt] {
        guard canUndoQuizRun(mark,ids:ids) else{throw GameError("挑战之后还做了别的操作，不能整体撤销；可在报告的「修改作答」里逐条删除。")}
        let attempts=Array(quizLog.suffix(ids.count))
        let before=writer.snapshot
        do{
            for _ in ids {_ = try engine.undo()}
            var next=snapshot;next.movement=mark.movement;next.movementBalances=mark.balances
            try writer.write(next)
        }catch{writer.snapshot=before;throw error}
        return attempts
    }
    /// The run was for the wrong student: its answers are taken back and recorded again for `player` (same
    /// questions, answers and times; rewards and steps as that student earns them). Returns the new operation ids.
    @discardableResult public func moveQuizRun(_ mark:QuizRunMark,ids:[String],to player:String)throws->[String] {
        guard engine.state.units[player]?.kind == .player else{throw GameError("没有这位同学。")}
        let attempts=try undoQuizRun(mark,ids:ids)
        var newIDs:[String]=[]
        for a in attempts {
            let id=UUID().uuidString
            try recordQuiz(actor:player,question:a.question,picks:a.picks,texts:a.texts,seconds:a.seconds,at:Date(timeIntervalSince1970:a.at),
                           free:true,challenge:true,askedAt:Date(timeIntervalSince1970:a.at-a.seconds),id:id)
            newIDs.append(id)
        }
        return newIDs
    }
}
