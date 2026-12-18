import SpriteKit
import Darwin
import ClassroomGameCore
import MeadowWorldSupport
import MeadowClassroomSupport

final class GameScene: SKScene {
    var classroomAdvanceTravel:((Double)throws->[OperationReceipt])?
    var selectingCampaignNode=false
    var onCampaignNodeSelected:((Int)->Void)?
    var onCampaignInteractionRequested:((Int)->Void)?
    var onCampaignEncounterSelected:((Int?)->Void)?
    private var lastCampaignUIUpdate:TimeInterval=0
    var campaign:MeadowCampaignSession?
    /// Opt-in flag for Auto-Chess campaign world sandbox: hides legacy demo travellers so Auto-Chess
    /// squads & banners render cleanly over the real Metal/SpriteKit Meadow or Sky Island world.
    var autoChessSandboxMode = false
    var onCampaignChanged:(()->Void)?
    var onCampaignError:((String)->Void)?
    var selectedCampaignPlayerID:String {guard let campaign else{return "p1"};return campaign.selectedPlayerID}
    var campaignCamera:MeadowCampaignCamera { .init(x:Double(cameraCenter.x),y:Double(cameraCenter.y),zoom:Double(zoom)) }
    private func campaignSiteSymbol(_ id:Int?)->String? {
        guard let id else{return nil}
        guard let campaign else{
            // Map preview (no trip yet): empty places show the shop / mini-game spot the seed gives them.
            guard world.definition.discoveries.contains(where:{$0.nodeID==id && $0.kind=="empty"}) else{return nil}
            let kind=CampaignSiteRules.kind(node:MapNode(id:id,name:"",kind:.empty),seed:world.definition.seed)
            return kind == .shop ? "商":kind == .arcade ? "戏":nil
        }
        guard let kind=campaign.siteKind(node:id) else{return nil}
        if campaign.engine.state.map.nodes.first(where:{$0.id==id})?.siteResolved==true{return "✓"}
        if kind == .satchel,campaign.quizQuestion(node:id) != nil {return "题"}
        return kind == .shop ? "商":kind == .spring ? "泉":kind == .arcade ? "戏":"事"
    }
    /// The person's own name when the teacher gave one, else the seat (P1, P2 ...).
    private func mapName(_ index:Int)->String {
        guard let campaign,index<campaign.playerIDs.count,let unit=campaign.engine.state.units[campaign.playerIDs[index]] else{return "P\(index + 1)"}
        return unit.shortName
    }
    /// Sets a map name plate, widening the plate to fit longer names (only when the text changes).
    private func setMapLabel(_ index:Int,_ text:String) {
        guard let label=actorLabels[index].children.compactMap({ $0 as? SKLabelNode }).first,label.text != text else{return}
        label.text=text
        let width=max(23,label.frame.width+10)
        if let plate=actorLabels[index] as? SKSpriteNode {MeadowShapeSprite.setRoundedRect(plate,CGSize(width:width,height:14),radius:3,fill:Self.plateFill,stroke:Self.plateStroke,lineWidth:0.6)}
    }
    func refreshCampaign() {
        guard let campaign,world != nil else{return}
        syncCampaignActors()
        refreshProfileFrames()
        simulation.selected=campaign.playerIDs.firstIndex(of:campaign.selectedPlayerID) ?? 0
        for (index,d) in world.definition.discoveries.enumerated() {
            // Scenery discoveries (trees, bushes) belong to the free-roam demo: no markers on a journey map.
            guard let id=d.nodeID,let node=campaign.engine.state.map.nodes.first(where:{$0.id==id}) else{discoveryNodes[index].isHidden=true;continue}
            discoveryNodes[index].isHidden=false
            let cleared=node.rewardCompleted || ((node.kind == .combat || node.kind == .boss) && !campaign.engine.state.units.values.contains{$0.kind == .monster && $0.nodeID==id && $0.isAlive}) || node.siteResolved == true
            let symbol=cleared ? "✓":campaignSiteSymbol(id) ?? ["combat":"战","boss":"首","reward":"奖","empty":"空"][node.kind.rawValue] ?? "?"
            discoveryNodes[index].children.compactMap{$0 as? SKLabelNode}.first?.text=symbol
            discoveryNodes[index].setPixelMarker(MeadowPixelMarker(symbol:symbol))
            if let banner = victoryBanners[id] {
                let wasHidden = banner.isHidden
                banner.isHidden = !cleared
                if cleared && wasHidden && victoryBannersInitialized {
                    banner.setScale(0.2)
                    banner.run(.sequence([.scale(to: 1.15, duration: 0.22), .scale(to: 1.0, duration: 0.14)]))
                }
            }
        }
        victoryBannersInitialized = true
        refreshCampaignRoute()
        updateActors(before:nil)
    }

    private var world: LivingWorld!
    private var simulation: JourneySimulation!
    private var actors: [SKSpriteNode] = []
    private var actorRoots: [SKNode] = []
    private var actorLabels: [SKNode] = []
    private var frames: [[[SKTexture]]] = []
    private var profileFrames:[String:[[SKTexture]]]=[:]
    private var profileLocomotion=Array(repeating:AuthoredLocomotion(plan:HeroFrames.locomotionPlan),count:7)
    /// 任意一位旅人（不管有没有自定义外观）
    private func campaignUnit(_ index:Int)->GameUnit? {
        guard let campaign,campaign.playerIDs.indices.contains(index) else{return nil};return campaign.engine.state.units[campaign.playerIDs[index]]
    }
    private func profileUnit(_ index:Int)->GameUnit? {
        guard let campaign,campaign.playerIDs.indices.contains(index),let unit=campaign.engine.state.units[campaign.playerIDs[index]],unit.appearance != nil else{return nil};return unit
    }
    /// One background bake at a time triggers one refresh (map refreshes come many times a second; each used to add
    /// its own callback, and hundreds of queued refreshes froze the main thread when the bake finished).
    private var profileBakeQueued=false
    /// Looks already baked once in the background: if the atlas cache dropped them again (220 MB, ~27 MB a look), load
    /// directly instead of queueing another bake, so a full cache cannot loop forever.
    private var profileBaked=Set<String>()
    private func queueProfileBake(_ look:PixelHeroLook){
        if profileBakeQueued {return}
        profileBakeQueued=true
        PixelHeroAtlas.prepare(map:[look]){[weak self] in
            guard let self else{return}
            self.profileBakeQueued=false;self.profileBaked.insert(look.key)
            self.refreshProfileFrames()
        }
    }
    func refreshProfileFrames(){
        guard let campaign,world != nil else{return}
        var active=Set<String>()
        for (index,id) in campaign.playerIDs.enumerated() {
            guard let unit=campaign.engine.state.units[id],frames.indices.contains(index) else{continue}
            guard let look=unit.appearance else{
                // 像素人物：没有自定义外观的旅人也按身上的武器、护甲画（用预设旅人的样子）
                guard PixelHeroAtlas.enabled,id != "p1" else{continue}
                let key="preset\(index%3)-\(unit.equipment.weapon ?? "none")-\(unit.equipment.armor ?? "none")";active.insert(key)
                if profileFrames[key]==nil{
                    // 还没烘好就先保持原来的样子，后台烘好再刷新（不在主线程现烘）
                    if let look=HeroFrames.pixelLook(heroIndex:index%3,weaponID:unit.equipment.weapon,armorID:unit.equipment.armor),!PixelHeroAtlas.isMapReady(look),!profileBaked.contains(look.key){
                        queueProfileBake(look);continue
                    }
                    profileFrames[key]=HeroFrames.load(index%3+1,weaponID:unit.equipment.weapon,armorID:unit.equipment.armor)
                }
                frames[index]=profileFrames[key]!
                if waitingLook.remove(id) != nil {popIn(id)}
                continue
            }
            let ai=HeroFrames.appearanceIDs.firstIndex(of:look.body) ?? 0,armor=look.armor(worn:unit.equipment.armor)
            let key="\(look.visualKey)-\(unit.equipment.weapon ?? "none")-\(armor ?? "none")";active.insert(key)
            if profileFrames[key]==nil{
                if let pixel=HeroFrames.pixelLook(heroIndex:0,appearanceIndex:ai,weaponID:unit.equipment.weapon,armorID:armor,hair:look.hair,hairColor:look.hairColor,face:look.face),!PixelHeroAtlas.isMapReady(pixel),!profileBaked.contains(pixel.key){
                    queueProfileBake(pixel);continue
                }
                profileFrames[key]=HeroFrames.load(1,appearanceIndex:ai,weaponID:unit.equipment.weapon,armorID:armor,hair:look.hair,hairColor:look.hairColor,face:look.face)
            }
            frames[index]=profileFrames[key]!
            if waitingLook.remove(id) != nil {popIn(id)}
        }
        profileFrames=profileFrames.filter{active.contains($0.key)}
    }
    private var layeredP1Frames: [SKTexture]?
    private(set) var layeredPreview = false
    private var walks = [WalkCycle(), WalkCycle(), WalkCycle()]
    private var p1Locomotion = AuthoredLocomotion(plan: HeroFrames.locomotionPlan, timing: HeroFrames.p1GaitTiming)
    private var breathing = [HeroBreathing](repeating: HeroBreathing(), count: 3)
    private(set) var p1AppearanceIndex = 0
    private var p1AppearanceFrames: [String: [[SKTexture]]] = [:]
    private(set) var p1WeaponID:String?="trainingSword"
    private(set) var p1ArmorID:String?
    private(set) var gaitTest: GaitTest?
    private var gaitHiddenNodes: [(SKNode, Bool)] = []
    private var gaitMapCamera: (CGPoint, CGFloat)?
    private var battlePreviewCamera: (CGPoint, CGFloat)?
    /// Where the camera is gliding to (the newly selected traveller).
    private var cameraGlide: CGPoint?
    /// Face + arrow on the screen edge for travellers outside the view, by player id.
    private var edgeMarkers: [String: SKNode] = [:]
    private var gaitSunWasHidden = false
    private var discoveryNodes: [SKNode] = []
    private var victoryBanners: [Int: SKSpriteNode] = [:]
    private var victoryBannersInitialized = false
    private var discovered = Set<Int>()
    private var pendingDiscovery: Int?
    private var lastTime: TimeInterval = 0
    private var environmentTime: TimeInterval = 0
    private var frameWindowStart: TimeInterval = 0
    private var frameCounter = 0
    private var measuredFPS: Double = 0
    private var metricSamples: [[String: Any]] = []
    private var baseScale: CGFloat = 1
    private var referenceViewportSize: CGSize?
    private var cameraCenter = CGPoint(x: 640, y: 360)
    private var demoPhase = 0
    private(set) var zoom: CGFloat = 1
    var isRunning: Bool { if let campaign{return campaign.isMoving};return gaitTest.map { !$0.paused } ?? simulation?.isPlaying ?? false }
    var shadowReady = false
    var shadowFrames = 0
    var shadowMapSize = 0
    var gpuFallbackCount = 0
    var groundDrawableScale: Double = 1
    var startupMetrics: [String: Double] = [:]
    private(set) var setupTimings: [String: Double] = [:]
    var onForegroundReady: (() -> Void)?
    private var initialFrames = 0
    var onWorldReady: ((LivingWorld) -> Void)?
    var onPlaybackChanged: ((Bool) -> Void)?
    var onSelectionChanged: ((String) -> Void)?
    var onDiagnostics: ((String) -> Void)?
    var onMetrics: ((String) -> Void)?
    var onDiscovery: ((String) -> Void)?
    /// The walking party stopped on a node (the end of its route).
    var onArrival: ((Int) -> Void)?
    private static let ringColor = SKColor(red: 1, green: 0.89, blue: 0.56, alpha: 0.9)
    private static let routeColor = SKColor(red:1,green:0.85,blue:0.42,alpha:0.65)
    private static let plateFill = SKColor(red: 0.18, green: 0.23, blue: 0.25, alpha: 0.9)
    private static let plateStroke = SKColor(red: 0.78, green: 0.70, blue: 0.46, alpha: 0.25)
    // Sprites drawn once (MeadowShapeSprite), not SKShapeNodes re-stroked on the CPU every frame.
    private let selectionRing = MeadowShapeSprite.ellipse(CGSize(width: 30, height: 12), stroke: ringColor, lineWidth: 1.5)
    private let destinationRing = MeadowShapeSprite.ellipse(CGSize(width: 25, height: 10), stroke: ringColor, lineWidth: 2)
    private let campaignRoute = SKSpriteNode()
    private var campaignRouteKey = ""

    private func refreshCampaignRoute() {
        guard world != nil else{return}
        guard let route=campaign?.routeReadout,let end=route.points.last,!route.arrived else{
            campaignRoute.isHidden=true;destinationRing.isHidden=true;return
        }
        let path=CGMutablePath()
        for (index,p) in route.points.enumerated() {
            let point=LivingWorld.position(CGPoint(x:p.x,y:p.y))
            if index==0{path.move(to:point)}else{path.addLine(to:point)}
        }
        // The route is redrawn into its texture only when it changes.
        let key=route.points.map{"\($0.x),\($0.y)"}.joined(separator:";")
        if key != campaignRouteKey {campaignRouteKey=key;MeadowShapeSprite.set(campaignRoute,path:path,fill:nil,stroke:Self.routeColor,lineWidth:2)}
        campaignRoute.isHidden=false
        destinationRing.position=LivingWorld.position(CGPoint(x:end.x,y:end.y));destinationRing.isHidden=false
    }
    func travelCampaign(to node:Int) {
        guard let campaign else{return}
        do {
            let plan=try campaign.beginTravel(to:node,actor:selectedCampaignPlayerID)
            onCampaignEncounterSelected?(node);refreshCampaignRoute()
            onDiscovery?(plan.message);onPlaybackChanged?(true);onCampaignChanged?()
        }catch{onCampaignError?(error.localizedDescription)}
    }
    private let reviewMode = ProcessInfo.processInfo.arguments.contains("-visualReview")
    private let demoMode = ProcessInfo.processInfo.arguments.contains("-visualDemo")

    func prepare(_ prepared: PreparedMeadow, progress: @escaping (Double) -> Void, completion: @escaping () -> Void) {
        let began = ProcessInfo.processInfo.systemUptime
        let staged = LivingWorld(definition: prepared.definition, roadMask: prepared.roadMask,
            terrainField: prepared.terrainField, waterFlowField: prepared.waterFlowField, waterSystem: prepared.waterSystem,
            props: prepared.props, textures: prepared.textures, effects: prepared.effects,
            deferProps: true, renderTerrain: prepared.renderer == nil)
        setupTimings["worldInit"] = ProcessInfo.processInfo.systemUptime - began
        staged.populate(prepared.props, progress: progress) { [weak self] in
            let began = ProcessInfo.processInfo.systemUptime
            self?.installWorld(staged, heroes: prepared.heroes)
            self?.setupTimings["markersActorsReset"] = ProcessInfo.processInfo.systemUptime - began
            self?.setupTimings["propsBatchMax"] = staged.longestPopulateBatchSeconds
            completion()
        }
    }

    func refreshDiagnostics() { publishDiagnostics() }

    /// Synchronizes Auto-Chess cleared flags & landmark badges on the real LivingWorld.
    func syncAutoChessProgress(clearedStages: Int, currentStage: Int, nodeStages: [Int: Int]) {
        guard world != nil else { return }
        for (index, d) in world.definition.discoveries.enumerated() where index < discoveryNodes.count {
            guard let id = d.nodeID, let stage = nodeStages[id] else {
                discoveryNodes[index].isHidden = true
                continue
            }
            discoveryNodes[index].isHidden = false
            let cleared = stage > 0 && stage <= clearedStages
            let symbol = cleared ? "✓" : (d.kind == "boss" ? "首" : "战")
            discoveryNodes[index].children.compactMap { $0 as? SKLabelNode }.first?.text = symbol
            discoveryNodes[index].setPixelMarker(MeadowPixelMarker(symbol: symbol))
            if stage == currentStage && !cleared {
                if discoveryNodes[index].action(forKey: "acPulse") == nil {
                    let pulse = SKAction.repeatForever(.sequence([
                        .scale(to: 1.16, duration: 0.55),
                        .scale(to: 0.96, duration: 0.55)
                    ]))
                    discoveryNodes[index].run(pulse, withKey: "acPulse")
                }
            } else {
                discoveryNodes[index].removeAction(forKey: "acPulse")
                discoveryNodes[index].setScale(1.0)
            }
            if let banner = victoryBanners[id] {
                let wasHidden = banner.isHidden
                banner.isHidden = !cleared
                if cleared && wasHidden && victoryBannersInitialized {
                    banner.setScale(0.2)
                    banner.run(.sequence([.scale(to: 1.15, duration: 0.22), .scale(to: 1.0, duration: 0.14)]))
                }
            }
        }
        victoryBannersInitialized = true
    }

    private func installWorld(_ prepared: LivingWorld, heroes: [[[SKTexture]]]? = nil) {
        world = prepared
        if let heroes { frames = heroes }
        addChild(world)
        simulation = JourneySimulation(network: world.network, spawn: world.definition.spawn?.point)
        buildMarkers(); buildActors(); reset()
    }

    override func didMove(to view: SKView) {
        activate(background: SKColor(red: 0.31, green: 0.38, blue: 0.15, alpha: 1))
    }

    func activateForMetalRenderer() { activate(background: .clear) }

    private func activate(background: SKColor) {
        backgroundColor = background
        if world == nil { installWorld(LivingWorld(definition: .load())) }
        layoutWorld()
        onWorldReady?(world)
        if ProcessInfo.processInfo.arguments.contains("-alignmentReview") {
            world.children.forEach { $0.isHidden = true }
            world.sunlightOverlay?.isHidden = true
            for point in [CGPoint(x: 540, y: 300), CGPoint(x: 740, y: 300), CGPoint(x: 640, y: 440)] {
                let marker = SKShapeNode(circleOfRadius: 3)
                marker.fillColor = .red; marker.strokeColor = .clear
                marker.position = LivingWorld.position(point); marker.zPosition = 100000
                world.addChild(marker)
            }
        }
        if demoMode && world.definition.startNodeID == nil { togglePlayback() }
    }

    private func buildMarkers() {
        victoryBanners.removeAll()
        victoryBannersInitialized = false
        let start: SKSpriteNode = world.definition.startNodeID != nil ? MeadowShapeSprite.hitArea(radius: 10)
            : MeadowShapeSprite.circle(10, fill: SKColor(red: 0.96, green: 0.85, blue: 0.52, alpha: 1), stroke: SKColor(red: 0.40, green: 0.24, blue: 0.11, alpha: 1), lineWidth: 2.5)
        start.position = LivingWorld.position(world.definition.landmarkBadgePoint(nodeID:world.definition.startNodeID) ?? world.definition.spawn?.point ?? CGPoint(x: 285, y: 442))
        start.name = world.definition.startNodeID.map { "landmark-\($0)" }
        start.zPosition = world.definition.startNodeID == nil ? 65:22500
        if world.definition.startNodeID != nil { start.setPixelMarker(.camp) }
        world.addChild(start)
        for (index, discovery) in world.definition.discoveries.enumerated() {
            let root = SKNode()
            root.position = LivingWorld.position(world.definition.landmarkBadgePoint(nodeID:discovery.nodeID) ?? (discovery.kind == nil ? CGPoint(x: discovery.x + 28, y: discovery.y - 40) : CGPoint(x:discovery.x,y:discovery.y-24)))
            root.zPosition = 22500
            root.name = "discovery-\(index)"
            // Invisible hit disc (taps still land on the node) + the floating pixel icon; the label keeps the marker's
            // state as text but is not drawn.
            let diamond = MeadowShapeSprite.hitArea(radius: 15)
            diamond.name = root.name
            root.addChild(diamond)
            let label = SKLabelNode(fontNamed: "Georgia-Bold")
            label.isHidden = true
            label.text = campaignSiteSymbol(discovery.nodeID) ?? ["combat":"战","boss":"首","reward":"奖","empty":"空"][discovery.kind ?? ""] ?? "?"
            label.fontSize = 20
            label.fontColor = SKColor(red: 1, green: 0.95, blue: 0.81, alpha: 1)
            label.verticalAlignmentMode = .center
            label.name = root.name
            root.addChild(label)
            root.setPixelMarker(MeadowPixelMarker(symbol:label.text ?? "?"))
            world.addChild(root)
            discoveryNodes.append(root)
            let footprint = MeadowShapeSprite.ellipse(CGSize(width: 18, height: 8), stroke: SKColor(red: 0.87, green: 0.73, blue: 0.46, alpha: 0.55), lineWidth: 1)
            footprint.position = LivingWorld.position(CGPoint(x: discovery.x, y: discovery.y))
            footprint.zPosition = 65
            world.addChild(footprint)
            // Cleared-node victory banner planted beside each landmark (revealed when cleared)
            if let nid = discovery.nodeID, let landmark = world.definition.props.first(where: { $0.nodeID == nid }) {
                let tex = world.texture("MapPropVictoryBanner")
                let bw: CGFloat = 40
                let bh = bw * tex.size().height / max(1, tex.size().width)
                let banner = SKSpriteNode(texture: tex, size: CGSize(width: bw, height: bh))
                let bx = landmark.x + landmark.width * 0.48
                let by = landmark.y + 8
                banner.anchorPoint = CGPoint(x: 0.28, y: 0.05)
                banner.position = LivingWorld.position(CGPoint(x: bx, y: by))
                banner.zPosition = 10000 + by + 2
                banner.isHidden = true
                banner.name = "victory-banner-\(nid)"
                world.effects.apply(world.effects.vegetation, to: banner,
                                    origin: CGPoint(x: bx, y: by - bh * 0.45),
                                    extent: CGSize(width: bw, height: bh), wind: 0.95, phase: Float(bx * 0.04))
                world.addChild(banner)
                victoryBanners[nid] = banner
            }
        }
        selectionRing.zPosition = 66
        selectionRing.isHidden = true
        world.addChild(selectionRing)
        destinationRing.zPosition = 67
        destinationRing.isHidden = true
        world.addChild(destinationRing)
        campaignRoute.zPosition=64
        campaignRoute.isHidden=true;world.addChild(campaignRoute)
    }

    /// Who the traveller sprites belong to, in order (the party is sorted by id, so a join or leave shifts them).
    private var actorIDs:[String]=[]
    /// Newcomers whose pixel look is still baking: hidden until it is ready, then they pop in.
    private var waitingLook=Set<String>()
    /// Someone joined or left (the teacher's hero, a removed student): rebuild only the traveller sprites, keeping
    /// everyone's textures and walk state, instead of reloading the whole map.
    private func syncCampaignActors() {
        guard let campaign,world != nil,gaitTest == nil else{return}
        let ids=campaign.playerIDs
        guard ids != actorIDs else{return}
        if actorIDs.isEmpty {actorIDs=ids;if actorRoots.count==ids.count {return}}
        var oldFrames:[String:[[SKTexture]]]=[:],oldWalks:[String:WalkCycle]=[:],oldLoco:[String:AuthoredLocomotion]=[:]
        for (i,id) in actorIDs.enumerated() {
            if frames.indices.contains(i){oldFrames[id]=frames[i]}
            if walks.indices.contains(i){oldWalks[id]=walks[i]}
            if profileLocomotion.indices.contains(i){oldLoco[id]=profileLocomotion[i]}
        }
        let newcomers=ids.filter{oldFrames[$0]==nil}
        for node in actorRoots {node.removeFromParent()};for node in actorLabels {node.removeFromParent()}
        actorRoots=[];actors=[];actorLabels=[]
        // A newcomer borrows any loaded frames until its own look is ready (it stays hidden meanwhile).
        let placeholder=frames.first ?? HeroFrames.load(1)
        frames=ids.map{oldFrames[$0] ?? placeholder}
        buildActors()
        walks=ids.map{oldWalks[$0] ?? WalkCycle()};while walks.count<3 {walks.append(WalkCycle())}
        for (i,id) in ids.enumerated() where i<profileLocomotion.count {profileLocomotion[i]=oldLoco[id] ?? AuthoredLocomotion(plan:HeroFrames.locomotionPlan)}
        actorIDs=ids
        simulation.selected=ids.firstIndex(of:campaign.selectedPlayerID) ?? 0
        waitingLook=waitingLook.intersection(ids).union(PixelHeroAtlas.enabled ? newcomers.filter{$0 != "p1"}:[])
        for id in newcomers where !waitingLook.contains(id) {popIn(id)}
    }
    /// The map entrance: a quick drop with a flash ring at the traveller's feet (driven per frame in updateActors).
    private var entranceAt:[String:TimeInterval]=[:]
    private var entranceRings:[String:SKSpriteNode]=[:]
    private func popIn(_ id:String) {
        entranceAt[id]=environmentTime
        entranceRings[id]?.removeFromParent()
        let ring=MeadowShapeSprite.ellipse(CGSize(width:30,height:12),stroke:Self.ringColor,lineWidth:2.5)
        world.addChild(ring);entranceRings[id]=ring
    }
    /// Entrance progress for `id` at this frame: (alpha, scale) of the traveller; finished entrances clean up.
    private func entranceLook(_ id:String,root:SKNode)->(CGFloat,CGFloat) {
        guard let at=entranceAt[id] else{return (1,1)}
        let t=CGFloat(environmentTime-at)
        if let ring=entranceRings[id] {
            let r=min(1,t/0.55);ring.position=root.position;ring.zPosition=root.zPosition-1
            ring.setScale(1+r*2.2);ring.alpha=1-r
        }
        if t>=0.6 {entranceAt[id]=nil;entranceRings.removeValue(forKey:id)?.removeFromParent();return (1,1)}
        let alpha=min(1,t/0.18)
        let scale=t<0.2 ? 1.6-3.75*t:(t<0.34 ? 0.85+(t-0.2)/0.14*0.15:1)
        return (alpha,scale)
    }
    private func buildActors() {
        walks=Array(repeating:WalkCycle(),count:max(3,campaign?.playerIDs.count ?? 3))
        for index in 0..<(campaign?.playerIDs.count ?? 3) {
            if frames.count <= index { frames.append(HeroFrames.load(index%3 + 1)) }
            let directions = frames[index]
            let root = SKNode()
            root.name = "hero-\(index)"
            let sprite = SKSpriteNode(texture: directions[0][0], size: CGSize(width: 64, height: 64))
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0.125)
            sprite.name = root.name
            sprite.zPosition = 1
            root.addChild(sprite)
            world.addChild(root)
            actorRoots.append(root)
            actors.append(sprite)
            let plate = MeadowShapeSprite.roundedRect(CGSize(width: 23, height: 14), radius: 3, fill: Self.plateFill, stroke: Self.plateStroke, lineWidth: 0.6)
            plate.name = root.name
            let label = SKLabelNode(fontNamed: "PingFangSC-Semibold")
            label.text = "P\(index + 1)"
            label.fontSize = 10
            label.verticalAlignmentMode = .center
            label.fontColor = .white
            label.name = root.name
            plate.addChild(label)
            plate.zPosition = 23000
            world.addChild(plate)
            actorLabels.append(plate)
        }
    }

    override func didChangeSize(_ oldSize: CGSize) { layoutWorld() }

    /// Keep map object sizes tied to the app canvas when its viewport narrows.
    /// The renderer continues to capture this scene's actual transform for terrain and shadows.
    func resizeMapViewport(to viewportSize: CGSize, referenceSize: CGSize) {
        guard size != viewportSize || referenceViewportSize != referenceSize else { return }
        referenceViewportSize = referenceSize
        if size != viewportSize { size = viewportSize }
        else { layoutWorld() }
        publishDiagnostics()
    }

    private func layoutWorld() {
        guard world != nil, size.width > 0, size.height > 0 else { return }
        if gaitTest != nil {
            let scale = max(0.1, min(size.width / 470, (size.height - 220) / 270))
            world.setScale(scale)
            world.position = CGPoint(x: size.width / 2 - 640 * scale, y: size.height / 2 + 400 * scale)
            world.attachSunlight(to: self)
            return
        }
        let bounds = world.worldBounds
        if battlePreviewCamera != nil {
            // Crop a useful map window instead of shrinking the whole map into it.
            let reference = referenceViewportSize ?? size
            baseScale = max(min(reference.width / 1280, reference.height / (campaign == nil ? (world.definition.mapHeight ?? 720):720)),
                            max(size.width / bounds.width, size.height / bounds.height))
        } else {
            baseScale = min(size.width / 1280, size.height / (campaign == nil ? (world.definition.mapHeight ?? 720):720))
        }
        let scale = baseScale * zoom
        let halfWidth = size.width / scale / 2
        let halfHeight = size.height / scale / 2
        func clamp(_ value: CGFloat, low: CGFloat, high: CGFloat, fallback: CGFloat) -> CGFloat {
            low <= high ? min(high, max(low, value)) : fallback
        }
        cameraCenter.x = clamp(cameraCenter.x, low: bounds.minX + halfWidth,
                               high: bounds.maxX - halfWidth, fallback: bounds.midX)
        cameraCenter.y = clamp(cameraCenter.y, low: bounds.minY + halfHeight,
                               high: bounds.maxY - halfHeight, fallback: bounds.midY)
        world.setScale(scale)
        world.position = CGPoint(x: size.width / 2 - cameraCenter.x * scale,
                                 y: size.height / 2 + cameraCenter.y * scale)
        world.attachSunlight(to: self)
    }

    func setZoom(_ value: CGFloat, anchorInView: CGPoint? = nil) {
        guard world != nil, gaitTest == nil else { return }
        let anchor = anchorInView.map { CGPoint(x: $0.x, y: size.height - $0.y) }
            ?? CGPoint(x: size.width / 2, y: size.height / 2)
        let previous = world.convert(anchor, from: self)
        zoom = min(1.8, max(1, value))
        let scale = baseScale * zoom
        cameraCenter = CGPoint(x: previous.x - (anchor.x - size.width / 2) / scale,
                               y: -previous.y + (anchor.y - size.height / 2) / scale)
        layoutWorld()
        publishDiagnostics()
    }

    /// Focus the selected traveller without changing the map's object scale.
    /// The original zoom and camera center are restored when the pane closes.
    func beginBattlePreviewCamera() {
        guard world != nil, gaitTest == nil, battlePreviewCamera == nil else { return }
        battlePreviewCamera = (cameraCenter, zoom)
        cameraCenter = actorPoint(simulation.selected)
        layoutWorld()
        publishDiagnostics()
    }

    func endBattlePreviewCamera() {
        guard let saved = battlePreviewCamera else { return }
        cameraCenter = saved.0
        zoom = saved.1
        battlePreviewCamera = nil
        layoutWorld()
        publishDiagnostics()
    }

    func panBy(_ translation: CGPoint) {
        guard world != nil, gaitTest == nil else { return }
        let scale = baseScale * zoom
        cameraCenter.x -= translation.x / scale
        cameraCenter.y -= translation.y / scale
        layoutWorld()
        publishDiagnostics()
    }

    func togglePlayback() {
        if gaitTest != nil { gaitTest?.paused.toggle(); return }
        simulation.togglePlayback()
        onPlaybackChanged?(simulation.isPlaying)
        publishDiagnostics()
    }

    func toggleGaitTest() {
        guard world != nil, simulation != nil else { return }
        if gaitTest == nil {
            gaitMapCamera = (cameraCenter, zoom)
            gaitTest = GaitTest()
            gaitHiddenNodes = world.children.filter { node in
                !actorRoots.contains(where: { $0 === node }) && !actorLabels.contains(where: { $0 === node })
            }.map { ($0, $0.isHidden) }
            for (node, _) in gaitHiddenNodes { node.isHidden = true }
            gaitSunWasHidden = world.sunlightOverlay?.isHidden ?? false
            world.sunlightOverlay?.isHidden = true
        } else {
            layeredPreview = false
            gaitTest = nil
            for (node, hidden) in gaitHiddenNodes { node.isHidden = hidden }
            gaitHiddenNodes.removeAll()
            world.sunlightOverlay?.isHidden = gaitSunWasHidden
            if let saved = gaitMapCamera { cameraCenter = saved.0; zoom = saved.1 }
            gaitMapCamera = nil
        }
        layoutWorld(); updateActors(before: nil)
        onPlaybackChanged?(isRunning)
        publishDiagnostics()
    }

    func setGaitDirection(_ direction: Int) {
        guard gaitTest != nil else { return }
        guard !layeredPreview || direction == 0 else { return }
        gaitTest?.select(direction); updateActors(before: nil); publishDiagnostics()
    }

    func toggleLayeredPreview() {
        guard gaitTest != nil, HeroFrames.layeredPrototypeAvailable else { return }
        if !layeredPreview {
            if layeredP1Frames == nil { layeredP1Frames = HeroFrames.loadLayeredP1BlueVariant() }
            layeredPreview = true
            gaitTest?.select(0)
        } else {
            layeredPreview = false
        }
        updateActors(before: nil)
        publishDiagnostics()
    }
    func toggleGaitPause() { gaitTest?.paused.toggle(); publishDiagnostics() }
    func selectP1Appearance(_ index:Int) {
        guard HeroFrames.appearanceTitles.indices.contains(index) else { return }
        p1AppearanceIndex=index;refreshP1EquipmentFrames()
    }
    func selectP1Loadout(appearance:Int,weapon:String?,armor:String?) {
        guard HeroFrames.appearanceIDs.indices.contains(appearance) else { return }
        p1AppearanceIndex=appearance;p1WeaponID=weapon;p1ArmorID=armor
        if world != nil { refreshP1EquipmentFrames() }
    }
    func selectP1Armor(_ id:String?) { p1ArmorID=id;refreshP1EquipmentFrames() }
    func selectP1Weapon(_ id:String?) { p1WeaponID=id;refreshP1EquipmentFrames() }
    private func refreshP1EquipmentFrames() {
        let key="\(p1AppearanceIndex)-\(p1WeaponID ?? "none")-\(p1ArmorID ?? "none")"
        if p1AppearanceFrames[key]==nil { p1AppearanceFrames[key]=HeroFrames.load(1,appearanceIndex:p1AppearanceIndex,weaponID:p1WeaponID,armorID:p1ArmorID) }
        frames[0]=p1AppearanceFrames[key]!
        p1AppearanceFrames=p1AppearanceFrames.filter { $0.key==key }
        // Same route, facing, distance phase and sole markers; only the texture changes.
        updateActors(before:nil);publishDiagnostics()
    }
    func toggleGaitSlow() { gaitTest?.slow.toggle(); publishDiagnostics() }
    func stepGait() {
        guard gaitTest != nil else { return }
        gaitTest?.step(); updateActors(before: nil); publishDiagnostics()
    }

    func reset() {
        guard world != nil else { return }
        if let gaitTest { setGaitDirection(layeredPreview ? 0 : gaitTest.facing); return }
        simulation.reset()
        if let campaign {
            simulation.selected=campaign.playerIDs.firstIndex(of:campaign.selectedPlayerID) ?? 0
            cameraCenter=CGPoint(x:campaign.snapshot.camera?.x ?? campaign.position(of:"p1").x,y:campaign.snapshot.camera?.y ?? campaign.position(of:"p1").y)
            zoom=CGFloat(campaign.snapshot.camera?.zoom ?? 1);walks=Array(repeating:WalkCycle(),count:max(3,campaign.playerIDs.count));p1Locomotion.reset()
            layoutWorld();refreshCampaign();onPlaybackChanged?(campaign.isMoving);return
        }
        pendingDiscovery = nil
        discovered.removeAll()
        for (index,node) in discoveryNodes.enumerated() {
            node.alpha = 1
            let kind=world.definition.discoveries[index].kind ?? ""
            let symbol=["combat":"战","boss":"首","reward":"奖","empty":"空"][kind] ?? "?"
            node.children.compactMap { $0 as? SKLabelNode }.first?.text = symbol
            node.setPixelMarker(MeadowPixelMarker(symbol:symbol))
        }
        selectionRing.isHidden = true
        destinationRing.isHidden = true
        walks = [WalkCycle(), WalkCycle(), WalkCycle()]
        p1Locomotion.reset()
        let mapH = world.definition.mapHeight ?? 720
        cameraCenter = CGPoint(x: 640, y: mapH / 2 + (autoChessSandboxMode && mapH > 720 ? 28 : 0))
        zoom = 1
        layoutWorld()
        updateActors(before: nil)
        onPlaybackChanged?(false)
        onSelectionChanged?("P1")
        publishDiagnostics()
    }

    override func update(_ currentTime: TimeInterval) {
        guard world != nil else { return }
        defer { lastTime = currentTime }
        guard lastTime > 0 else {
            frameWindowStart = currentTime
            return
        }
        let rawDelta = max(0, currentTime - lastTime)
        let delta = min(rawDelta, 0.1)
        environmentTime += delta
        world.update(time: environmentTime)
        if let target=cameraGlide,battlePreviewCamera==nil,gaitTest==nil {
            let before=cameraCenter,t=min(1,CGFloat(delta)*5)
            cameraCenter=CGPoint(x:cameraCenter.x+(target.x-cameraCenter.x)*t,y:cameraCenter.y+(target.y-cameraCenter.y)*t)
            layoutWorld()
            // Arrived (or held at the map edge by the clamp): stop gliding.
            if hypot(cameraCenter.x-before.x,cameraCenter.y-before.y)<0.3 {cameraGlide=nil}
        } else if battlePreviewCamera != nil {cameraGlide=nil}
        updateEdgeMarkers()
        if gaitTest != nil {
            gaitTest?.advance(delta)
            updateActors(before: nil)
        } else if let campaign {
            let previous=actors.indices.map{actorPoint($0)},wasMoving=campaign.isMoving
            let p1Requested=campaign.isMoving && campaign.travel?.actors.contains("p1")==true
            if campaign.isMoving && (!p1Requested || p1Locomotion.allowsTravel(requested:true)) {
                let h=campaign.heading,projection=WalkCycle.projectedScale(dx:CGFloat(h.x),dy:CGFloat(h.y))
                let speed=(campaign.travel?.actors.compactMap{campaign.playerIDs.firstIndex(of:$0)}.map{JourneySimulation.speed(for:$0)}.min()) ?? JourneySimulation.speed(for:0)
                do {
                    let amount=delta*Double(speed*projection)
                    let receipts=try classroomAdvanceTravel?(amount) ?? campaign.advanceTravel(distance:amount)
                    // The bar ran out: the move ended as far as it went (at a node, or at a spot on the road).
                    if let cut=campaign.lastTravelCut {
                        campaign.lastTravelCut=nil
                        func name(_ id:Int?)->String? {id.flatMap{n in campaign.engine.state.map.nodes.first{$0.id==n}?.name}}
                        refreshCampaign();onCampaignChanged?()
                        let place=name(cut.node) ?? (name(cut.destination).map{"去\($0)的路上"} ?? "路上")
                        onCampaignError?("移动用完了，队伍走到\(place)停下。补充移动后再点目的地。")
                        if let node=cut.node,campaign.travel==nil {onArrival?(node)}
                    } else if let receipt=receipts.last {
                        refreshCampaign();onCampaignChanged?()
                        let coins=receipt.after.players.reduce(0){$0+$1.coins}-receipt.before.players.reduce(0){$0+$1.coins}
                        if coins>0 {onDiscovery?("小队获得金币 ＋\(coins)")}
                        else if campaign.travel==nil{onDiscovery?("已抵达")}
                        if campaign.travel==nil{onArrival?(receipt.after.units[campaign.selectedPlayerID]?.nodeID ?? -1)}
                    }
                } catch {campaign.pauseAfterFailure();onCampaignError?(error.localizedDescription)}
            }
            updateActors(before:previous,seconds:delta)
            if (wasMoving || campaign.isMoving) && environmentTime-lastCampaignUIUpdate>=0.1 {lastCampaignUIUpdate=environmentTime;refreshCampaignRoute();onCampaignChanged?()}
            if wasMoving && !campaign.isMoving && campaign.hasPendingTravel && campaign.movementRemaining<=0.000001{onCampaignError?("移动条耗尽，点击补充移动后可继续原路线。")}
            if wasMoving != campaign.isMoving {onPlaybackChanged?(campaign.isMoving);onCampaignChanged?()}
        } else {
            let previous = actors.indices.map { simulation.point(for: $0) }
            let wasPlaying = simulation.isPlaying
            let requested = simulation.isPlaying && !simulation.travelers[0].isWaiting
            simulation.advance(delta, p1CanTravel: p1Locomotion.allowsTravel(requested: requested))
            updateActors(before: previous, seconds: delta)
            if wasPlaying != simulation.isPlaying { onPlaybackChanged?(simulation.isPlaying) }
            if let discovery = pendingDiscovery, simulation.travelers[simulation.selected].isWaiting {
                completeDiscovery(discovery)
                pendingDiscovery = nil
            }
            if !simulation.isPlaying && simulation.mode == .destination { destinationRing.isHidden = true }
            if demoMode { updateDemo() }
        }
        frameCounter += 1
        if currentTime - frameWindowStart >= 1 {
            measuredFPS = Double(frameCounter) / (currentTime - frameWindowStart)
            frameCounter = 0
            frameWindowStart = currentTime
            publishDiagnostics(record: true)
        }
    }

    override func didFinishUpdate() {
        guard world != nil, simulation != nil else { return }
        initialFrames += 1
        if initialFrames == 1 { DispatchQueue.main.async { [weak self] in self?.onForegroundReady?() } }
    }

    func metalFrame(viewSize: CGSize) -> MeadowFrameState? {
        guard let world, simulation != nil else { return nil }
        let heroIndices: [Int]
        if autoChessSandboxMode {
            heroIndices = []
        } else {
            heroIndices = campaign != nil ? Array(0..<campaign!.playerIDs.count):(layeredPreview ? [0, 1] : Array(actors.indices))
        }
        let heroes = heroIndices.map { index -> MeadowHeroCaster in
            let pose = actorPose(index)
            let u=profileUnit(index),look=u?.appearance
            // 像素人物：没有自定义外观的旅人投影也要带上身上的武器、护甲（和地图上画的一致）
            let worn=PixelHeroAtlas.enabled && u == nil ? campaignUnit(index):nil
            return MeadowHeroCaster(index: layeredPreview || look != nil ? 0 : index%3, foot: actorPoint(index), facing: pose.facing,
                                    frame: pose.frame, phase: pose.phase, hairID:look?.hair,hairColorID:look?.hairColor,faceID:look?.face,appearanceIndex: look.flatMap{HeroFrames.appearanceIDs.firstIndex(of:$0.body)} ?? (index == 0 ? p1AppearanceIndex : 0),weaponID:u != nil ? u!.equipment.weapon:(worn != nil ? worn!.equipment.weapon:(index == 0 ? p1WeaponID:"trainingSword")),armorID:look != nil ? look!.armor(worn:u?.equipment.armor):(worn != nil ? worn!.equipment.armor:(index == 0 ? p1ArmorID:nil)),
                                    breath: index < actors.count ? actors[index].yScale : 1)
        }
        return MeadowFrameState(world: world, camera: MeadowViewport(world: world, scene: self, viewSize: viewSize), time: environmentTime, heroes: heroes, includeEnvironment: gaitTest == nil)
    }

    private func actorPoint(_ index: Int) -> CGPoint {
        if let campaign,index<campaign.playerIDs.count {
            // Everyone standing on the same spot (a team, a late joiner) forms one small group by seat order: two side by
            // side, three or more in centred rows of three - nobody ends up hidden right behind someone else.
            let ids=campaign.playerIDs,id=ids[index],p=campaign.position(of:id)
            let group=ids.filter{let q=campaign.position(of:$0);return abs(q.x-p.x)<1 && abs(q.y-p.y)<1}
            let rank=group.firstIndex(of:id) ?? 0,n=group.count
            if n<=1 {return CGPoint(x:p.x,y:p.y)}
            if n==2 {return CGPoint(x:p.x+(rank==0 ? -10:10),y:p.y)}
            let row=rank/3,inRow=min(3,n-row*3),col=rank%3
            return CGPoint(x:p.x+(Double(col)-Double(inRow-1)/2)*28,y:p.y+Double(row)*24)
        }
        return gaitTest?.point(for:index) ?? simulation.point(for:index)
    }
    /// Name plates of a group standing side by side: every other one sits a line lower so the names do not overlap.
    private func labelDrop(_ index:Int)->CGFloat {
        guard let campaign,index<campaign.playerIDs.count else{return 0}
        let ids=campaign.playerIDs,p=campaign.position(of:ids[index])
        let group=ids.filter{let q=campaign.position(of:$0);return abs(q.x-p.x)<1 && abs(q.y-p.y)<1}
        guard group.count>=3,let rank=group.firstIndex(of:ids[index]) else{return 0}
        return rank%3==1 ? 13:0
    }
    private func actorPose(_ index: Int) -> HeroPose {
        if index != 0,profileUnit(index) != nil {
            let p=profileLocomotion[index]
            return HeroPose(heroIndex:0,facing:p.facing,frame:p.frame,phase:p.phase)
        }
        let modular = index == 0 && HeroFrames.locomotionPlan != nil
        return HeroPose(heroIndex: (layeredPreview && index < 2) || profileUnit(index) != nil ? 0 : index%3,
                        facing: gaitTest?.facing ?? (modular ? p1Locomotion.facing : walks[index].facing),
                        frame: gaitTest?.frame ?? (modular ? p1Locomotion.frame : walks[index].frame),
                        phase: gaitTest?.phase ?? (modular ? p1Locomotion.phase : walks[index].phase))
    }

    private func updateActors(before: [CGPoint]?, seconds: TimeInterval = 0) {
        if autoChessSandboxMode {
            for index in actors.indices {
                actors[index].isHidden = true
                actorLabels[index].isHidden = true
            }
            selectionRing.isHidden = true
            destinationRing.isHidden = true
            return
        }
        for index in actors.indices {
            let point = actorPoint(index)
            if gaitTest == nil, let before {
                walks[index].advance(from: before[index], to: point)
                if index != 0,profileUnit(index) != nil {
                    profileLocomotion[index].advance(from:before[index],to:point,seconds:seconds,requested:campaign.map{$0.isMoving && $0.travel?.actors.contains($0.playerIDs[index])==true} ?? false,headingHint:campaign.map{CGPoint(x:$0.heading.x,y:$0.heading.y)} ?? .zero)
                }
                if index == 0 {
                    p1Locomotion.advance(from: before[index], to: point, seconds: seconds,
                        requested: campaign.map{$0.isMoving && $0.travel?.actors.contains("p1")==true} ?? (simulation.isPlaying && !simulation.travelers[0].isWaiting),
                        headingHint: campaign.map{CGPoint(x:$0.heading.x,y:$0.heading.y)} ?? simulation.heading(for:0))
                }
            }
            let pose = actorPose(index)
            let visible = campaign != nil ? index<campaign!.playerIDs.count:(!layeredPreview || index < 2)
            let waiting=campaign.map{index<$0.playerIDs.count && waitingLook.contains($0.playerIDs[index])} ?? false
            actors[index].isHidden = !visible || waiting
            if let campaign,index<campaign.playerIDs.count {actors[index].alpha=campaign.engine.state.units[campaign.playerIDs[index]]?.isAlive==true ? 1:0.35}
            actorLabels[index].isHidden = !visible || waiting
            let gait = SIMD2(Float(pose.facing), Float(pose.frame))
            let texture: SKTexture
            if layeredPreview && index == 1, let layeredP1Frames {
                texture = layeredP1Frames[min(layeredP1Frames.count - 1, max(0, pose.frame - 1))]
            } else {
                texture = frames[layeredPreview ? 0 : index][pose.facing][pose.frame]
            }
            actors[index].texture = texture
            actors[index].xScale = HeroFrames.isMirrored(pose.facing) ? -1 : 1
            let alive = campaign.map { index < $0.playerIDs.count && $0.engine.state.units[$0.playerIDs[index]]?.isAlive == true } ?? true
            // The classroom draws up to 7 heroes: grow the breathing list with the cast.
            while breathing.count <= index { breathing.append(HeroBreathing()) }
            breathing[index].advance(idle: HeroBreathing.enabled && pose.frame == 0 && alive, seconds: seconds)
            actors[index].yScale = breathing[index].yScale(time: environmentTime, index: index)
            actors[index].warpGeometry = nil
            actors[index].position = pose.bodyOffset(size: actors[index].size)
            actorRoots[index].position = LivingWorld.position(point)
            if let campaign,index<campaign.playerIDs.count {
                let (alpha,scale)=entranceLook(campaign.playerIDs[index],root:actorRoots[index])
                actorRoots[index].alpha=alpha;actorRoots[index].setScale(scale)
            }
            actorRoots[index].zPosition = 10000 + point.y
            actorLabels[index].position = actorRoots[index].position + CGPoint(x: 0, y: -13 - labelDrop(index))
            setMapLabel(index, layeredPreview ? (index == 0 ? "P1 原图" : "P1 分层蓝靴") : mapName(index))
            world.effects.apply(world.effects.vegetation, to: actors[index],
                                origin: CGPoint(x: point.x, y: point.y - 24), extent: actors[index].size, gait: gait)
        }
        selectionRing.position = actorRoots[simulation.selected].position
    }

    func selectCampaignPlayer(_ id:String)throws {
        guard let campaign,let index=campaign.playerIDs.firstIndex(of:id) else{return}
        try campaign.selectPlayer(id);simulation.selected=index;selectionRing.position=actorRoots[index].position;onCampaignChanged?()
        // The camera glides over to whoever was picked.
        if battlePreviewCamera==nil {cameraGlide=actorPoint(index)}
    }
    private func order(to point: CGPoint, discovery: Int? = nil) {
        if let campaign {
            let actor=selectedCampaignPlayerID
            if let discovery,let target=world.definition.discoveries[discovery].nodeID {
                if selectingCampaignNode{onCampaignNodeSelected?(target);return}
                onCampaignEncounterSelected?(target)
                if campaign.isCompleted{onDiscovery?("行程已结算，可查看结果或返回设置");return}
                if campaign.travel==nil && campaign.engine.state.units[actor]?.nodeID==target{onCampaignInteractionRequested?(target);return}
                travelCampaign(to:target)
            }else{
                onCampaignEncounterSelected?(nil)
                if campaign.isCompleted{onDiscovery?("行程已结算，可查看结果或返回设置");return}
                if selectingCampaignNode{onDiscovery?("请点击需要编辑的建筑");return}
                do{let plan=try campaign.beginTravel(toRoadPoint:.init(Double(point.x),Double(point.y)),actor:actor);refreshCampaignRoute();onDiscovery?(plan.message);onPlaybackChanged?(true);onCampaignChanged?()}catch{onCampaignError?(error.localizedDescription)}
            }
            return
        }
        simulation.orderSelected(to: point)
        pendingDiscovery = discovery
        selectionRing.isHidden = false
        let goal = simulation.routes[simulation.selected].points.last!
        destinationRing.position = LivingWorld.position(goal)
        destinationRing.isHidden = false
        onPlaybackChanged?(simulation.isPlaying)
        publishDiagnostics()
    }

    private func completeDiscovery(_ index: Int) {
        guard !discovered.contains(index) else { return }
        discovered.insert(index)
        let marker = discoveryNodes[index]
        marker.children.compactMap { $0 as? SKLabelNode }.first?.text = "✓"
        marker.setPixelMarker(.done)
        for particle in 0..<24 {
            let dot = MeadowShapeSprite.circle(1.4, fill: SKColor(red: 1, green: 0.9, blue: 0.6, alpha: 1))
            dot.position = marker.position
            dot.zPosition = 23100
            world.addChild(dot)
            let angle = CGFloat(particle) * .pi / 12
            dot.run(.sequence([.group([
                .moveBy(x: cos(angle) * 35, y: sin(angle) * 20 + 16, duration: 1.6),
                .fadeOut(withDuration: 1.6)
            ]), .removeFromParent()]))
        }
        onDiscovery?("发现 · " + world.definition.discoveries[index].title)
        publishDiagnostics()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, world != nil, gaitTest == nil else { return }
        handleWorldTap(touch.location(in: world))
    }

    func handleTap(inView point: CGPoint) {
        guard world != nil, gaitTest == nil else { return }
        handleWorldTap(world.convert(CGPoint(x: point.x, y: size.height - point.y), from: self))
    }

    func classroomWorldPoint(_ point:CGPoint)->CGPoint? {
        guard let world else{return nil}
        let projection=MeadowViewport(world:world,scene:self,viewSize:size)
        return ClassroomCanvas.unproject(point,origin:projection.origin,
            xAxis:CGPoint(x:projection.xAxis.dx,y:projection.xAxis.dy),yAxis:CGPoint(x:projection.yAxis.dx,y:projection.yAxis.dy))
    }

    func classroomNode(atWorldPoint point:CGPoint)->Int? {
        guard let world else{return nil}
        let location=LivingWorld.position(point)
        // Badges and sprite frames use their real world positions, anchors and
        // dimensions. A roof is not approximated by the nearest node center.
        for (index,marker) in discoveryNodes.enumerated() where marker.calculateAccumulatedFrame().insetBy(dx:-6,dy:-6).contains(location) {
            if let id=world.definition.discoveries[index].nodeID{return id}
        }
        for node in world.children.sorted(by:{$0.zPosition>$1.zPosition}) {
            guard let name=node.name,name.hasPrefix("landmark-"),let id=Int(name.dropFirst(9)) else{continue}
            if node.frame.insetBy(dx:-6,dy:-6).contains(location){return id}
        }
        return nil
    }

    private func handleWorldTap(_ location: CGPoint) {
        if let index = actorRoots.indices.filter({campaign == nil || $0<campaign!.playerIDs.count}).min(by: {
            hypot(actorRoots[$0].position.x - location.x, actorRoots[$0].position.y + 17 - location.y) <
            hypot(actorRoots[$1].position.x - location.x, actorRoots[$1].position.y + 17 - location.y)
        }), hypot(actorRoots[index].position.x - location.x, actorRoots[index].position.y + 17 - location.y) < 30 {
            if let campaign {do{try campaign.selectPlayer(campaign.playerIDs[index])}catch{onCampaignError?(error.localizedDescription);return}}
            simulation.selected = index
            selectionRing.isHidden = false
            selectionRing.position = actorRoots[index].position
            onSelectionChanged?(mapName(index))
            publishDiagnostics()
            return
        }
        for index in discoveryNodes.indices where hypot(discoveryNodes[index].position.x - location.x,
                                                        discoveryNodes[index].position.y - location.y) < 25 {
            let item = world.definition.discoveries[index]
            order(to: CGPoint(x: item.x, y: item.y), discovery: index)
            return
        }
        if let name=world.nodes(at:location).first(where: { $0.name?.hasPrefix("landmark-") == true })?.name,
           let id=Int(name.dropFirst("landmark-".count)) {
            if let index=world.definition.discoveries.firstIndex(where:{$0.nodeID==id}) {
                let item=world.definition.discoveries[index]
                order(to:CGPoint(x:item.x,y:item.y),discovery:index);return
            }
            if let spawn=world.definition.spawn { order(to:spawn.point);return }
        }
        let point = CGPoint(x: location.x, y: -location.y)
        let projection = world.network.project(point)
        if projection.error <= 24 { order(to: projection.point) }
    }

    private func updateDemo() {
        guard world.definition.startNodeID == nil else { return }
        if environmentTime > 3, demoPhase == 0 {
            demoPhase = 1
            run(.customAction(withDuration: 1.4) { [weak self] _, elapsed in
                self?.setZoom(1 + CGFloat(elapsed) / 1.4 * 0.35)
            })
        }
        if environmentTime > 6, demoPhase == 1 {
            demoPhase = 2
            simulation.selected = 2
            let target = world.definition.discoveries[1]
            order(to: CGPoint(x: target.x, y: target.y), discovery: 1)
        }
        if environmentTime > 10, demoPhase == 2 {
            demoPhase = 3
            run(.customAction(withDuration: 1.5) { [weak self] _, elapsed in
                self?.setZoom(1.35 - CGFloat(elapsed) / 1.5 * 0.35)
            })
        }
    }

    private func residentMemoryMiB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.resident_size) / (1024 * 1024) : 0
    }

    private func publishDiagnostics(record: Bool = false) {
        guard world != nil, simulation != nil, size.width > 0, size.height > 0 else { return }
        let heroTargets = actors.indices.map { index -> [String: Double] in
            let local = actorRoots[index].position + CGPoint(x: 0, y: 17)
            let point = world.convert(local, to: self)
            return ["x": Double(point.x / size.width), "y": Double(1 - point.y / size.height)]
        }
        let goal = simulation.routes[min(simulation.routes.count-1,simulation.selected)].points.last!
        let orderPoint = world.convert(LivingWorld.position(CGPoint(x: 713, y: 252)), to: self)
        let memory = residentMemoryMiB()
        let metrics: [String: Any] = [
            "fps": measuredFPS, "residentMemoryMiB": memory,
            "startup": startupMetrics,
            "textureBudgetMiB": world.definition.textureBudgetMiB,
            "independentProps": gaitTest == nil ? world.objectCount : 0, "roads": gaitTest == nil ? world.network.edges.count : 0,
            "projectedShadows": (gaitTest == nil ? world.shadowCount : 0) + (layeredPreview ? 2 : actors.count), "shadowRenderer": "image-alpha relief Metal depth map", "shadowReady": shadowReady, "shadowFrames": shadowFrames,
            "shadowMapSize": shadowMapSize, "gpuFallbackCount": gpuFallbackCount, "groundDrawableScale": groundDrawableScale,
            "sunDirection": ["x": Double(world.effects.currentCast.dx), "y": Double(world.effects.currentCast.dy)],
            "environmentTime": environmentTime, "zoom": Double(zoom),
            "camera": ["scale": Double(baseScale * zoom),
                       "centerX": Double(cameraCenter.x), "centerY": Double(cameraCenter.y)],
            "selected": simulation.selected, "isPlaying": isRunning,
            "mode": gaitTest != nil ? "gaitTest" : (simulation.mode == .patrol ? "patrol" : "destination"),
            "gaitFacing": gaitTest?.facing ?? -1, "gaitPhase": Double(gaitTest?.phase ?? 0),
            "gaitFrame": gaitTest?.frame ?? -1, "gaitPaused": gaitTest?.paused ?? false,
            "gaitPoseCount": HeroFrames.authoredFrameCount(heroIndex: 0),
            "gaitAuthoredPose": gaitTest.map { HeroFrames.sourceColumn(frame: $0.frame) } ?? -1,
            "layeredPreview": layeredPreview, "layeredPreviewFrameCount": layeredP1Frames?.count ?? 0,
            "goal": ["x": Double(goal.x), "y": Double(goal.y)],
            "heroTargets": heroTargets,
            "orderPoint": ["x": Double(orderPoint.x / size.width), "y": Double(1 - orderPoint.y / size.height)],
            "discoveries": discovered.count
        ]
        if let data = try? JSONSerialization.data(withJSONObject: metrics, options: [.sortedKeys]),
           let text = String(data: data, encoding: .utf8) { onDiagnostics?(text) }
        onMetrics?(String(format: "%.0f FPS  ·  %d 物件\n纹理 %.1f MiB  ·  内存 %.0f MiB",
                          measuredFPS, world.objectCount, world.definition.textureBudgetMiB, memory))
        if record && reviewMode {
            metricSamples.append(metrics)
            if metricSamples.count > 30 { metricSamples.removeFirst() }
            if let data = try? JSONSerialization.data(withJSONObject: metricSamples, options: [.sortedKeys]) {
                let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                try? data.write(to: directory.appendingPathComponent("RuntimeMetrics.json"), options: .atomic)
            }
        }
    }
}

private extension CGPoint {
    static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
}

// Off-screen travellers: a round face on the nearest screen edge with an arrow pointing their way.
extension GameScene {
    fileprivate static let markerRadius:CGFloat=24
    func updateEdgeMarkers() {
        guard let campaign,gaitTest==nil,battlePreviewCamera==nil,world != nil else {edgeMarkers.values.forEach{$0.isHidden=true};return}
        // Room for the arrow and the name tag (both reach about r+19 from the centre).
        let inset=Self.markerRadius+22
        let safe=CGRect(x:inset,y:inset,width:max(1,size.width-inset*2),height:max(1,size.height-inset*2))
        let center=CGPoint(x:size.width/2,y:size.height/2)
        for (index,id) in campaign.playerIDs.enumerated() where index<actorRoots.count {
            let point=convert(actorRoots[index].position,from:world)
            let onScreen=CGRect(origin:.zero,size:size).insetBy(dx:-6,dy:-6).contains(point)
            guard let unit=campaign.engine.state.units[id],!onScreen else {edgeMarkers[id]?.isHidden=true;continue}
            let marker=edgeMarkers[id] ?? makeEdgeMarker(id:id,unit:unit,slot:index)
            marker.isHidden=false
            // Clamp the direction from the screen centre onto the inset rectangle.
            let dx=point.x-center.x,dy=point.y-center.y
            let sx=dx==0 ? CGFloat.greatestFiniteMagnitude:(safe.width/2)/abs(dx),sy=dy==0 ? CGFloat.greatestFiniteMagnitude:(safe.height/2)/abs(dy)
            let k=min(sx,sy,1)
            marker.position=CGPoint(x:center.x+dx*k,y:center.y+dy*k)
            marker.childNode(withName:"arrow")?.zRotation=atan2(dy,dx)
            // The name tag sits on the side away from the arrow, so a marker on the bottom edge keeps its name on screen.
            let tagY:CGFloat=dy<0 ? Self.markerRadius+10:-Self.markerRadius-10
            marker.childNode(withName:"tag")?.position.y=tagY;marker.childNode(withName:"name")?.position.y=tagY-5
            // The face sits inside the round crop node, so search below the marker, not just its direct children.
            if let face=marker.childNode(withName:".//face") as? SKSpriteNode,face.texture==nil,
               let image=PixelHeroAtlas.portrait(PixelHeroLook.battle(unit:unit,slot:index)) {face.texture=SKTexture(image:image);face.texture?.filteringMode = .nearest;face.color = .white}
        }
        for (id,marker) in edgeMarkers where !campaign.playerIDs.contains(id) {marker.removeFromParent();edgeMarkers[id]=nil}
    }
    /// Clicking an off-screen marker jumps the camera straight to that traveller. `viewPoint` is in view
    /// coordinates (y down). Returns whether a marker was hit.
    func jumpToEdgeMarker(atViewPoint viewPoint:CGPoint)->Bool {
        guard let campaign,battlePreviewCamera==nil,gaitTest==nil else{return false}
        let p=CGPoint(x:viewPoint.x,y:size.height-viewPoint.y),reach=Self.markerRadius+8
        guard let (id,_)=edgeMarkers.first(where:{!$0.value.isHidden && hypot($0.value.position.x-p.x,$0.value.position.y-p.y)<=reach}),
              let index=campaign.playerIDs.firstIndex(of:id) else{return false}
        cameraGlide=nil;cameraCenter=actorPoint(index);layoutWorld();updateEdgeMarkers()
        return true
    }
    private func makeEdgeMarker(id:String,unit:GameUnit,slot:Int)->SKNode {
        let r=Self.markerRadius
        let node=SKNode();node.zPosition=MeadowPostProcess.overlayDepth+2_000  // on-map UI (drawn after the grade, unblurred), above node plates
        let arrow=SKNode();arrow.name="arrow"
        let tip=CGMutablePath();tip.move(to:CGPoint(x:r+14,y:0));tip.addLine(to:CGPoint(x:r+2,y:9));tip.addLine(to:CGPoint(x:r+2,y:-9));tip.closeSubpath()
        let head=MeadowShapeSprite.sprite(tip,fill:SKColor(red:0.09,green:0.42,blue:0.53,alpha:1),stroke:.white,lineWidth:2,cacheKey:"edge-arrow-\(r)")
        arrow.addChild(head);node.addChild(arrow)
        let disc=MeadowShapeSprite.circle(r,fill:.white,stroke:SKColor(red:0.09,green:0.42,blue:0.53,alpha:1),lineWidth:3)
        node.addChild(disc)
        let face=SKSpriteNode(color:.clear,size:CGSize(width:r*1.8,height:r*1.8));face.name="face"
        // Keep the face inside the disc.
        let crop=SKCropNode();let mask=MeadowShapeSprite.circle(r-2,fill:.white);crop.maskNode=mask;crop.addChild(face);node.addChild(crop)
        let label=SKLabelNode(text:unit.shortName);label.fontName="PingFangSC-Semibold";label.fontSize=12;label.fontColor=SKColor(red:0.09,green:0.25,blue:0.31,alpha:1)
        label.position=CGPoint(x:0,y:-r-15);label.verticalAlignmentMode = .baseline
        let tag=MeadowShapeSprite.roundedRect(CGSize(width:max(30,label.frame.width+10),height:17),radius:8.5,fill:SKColor.white.withAlphaComponent(0.9))
        tag.name="tag";label.name="name"
        tag.position=CGPoint(x:0,y:-r-10);node.addChild(tag);node.addChild(label)
        addChild(node);edgeMarkers[id]=node;return node
    }
}
