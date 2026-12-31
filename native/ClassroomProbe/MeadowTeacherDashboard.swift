import SwiftUI
import simd
import ClassroomGameCore
import MeadowWorldSupport
import MeadowBattleSupport
import MeadowClassroomSupport

/// Teacher-only floating hover-fade hint system (never appears on external TV / student screen).
@MainActor final class TeacherHoverGuide: ObservableObject {
    struct Tip: Equatable {
        let title: String
        let detail: String
        let anchor: CGRect
    }

    static let shared = TeacherHoverGuide()
    @Published var active: Tip?
    private var pendingWork: DispatchWorkItem?
    private var currentKey: String?

    func enter(title: String, detail: String, anchor: CGRect) {
        let key = "\(title)|\(detail)"
        currentKey = key
        pendingWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.currentKey == key else { return }
            withAnimation(.easeOut(duration: 0.16)) {
                self.active = Tip(title: title, detail: detail, anchor: anchor)
            }
        }
        pendingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    func exit(title: String, detail: String) {
        let key = "\(title)|\(detail)"
        guard currentKey == key else { return }
        currentKey = nil
        pendingWork?.cancel()
        pendingWork = nil
        withAnimation(.easeOut(duration: 0.14)) {
            active = nil
        }
    }
}

private struct TeacherHoverHintModifier: ViewModifier {
    let title: String
    let detail: String
    @State private var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { frame = geo.frame(in: .named("teacherDashboard")) }
                        .onChange(of: geo.frame(in: .named("teacherDashboard"))) { _, next in
                            frame = next
                        }
                }
            )
            .onHover { inside in
                if inside {
                    TeacherHoverGuide.shared.enter(title: title, detail: detail, anchor: frame)
                } else {
                    TeacherHoverGuide.shared.exit(title: title, detail: detail)
                }
            }
    }
}

extension View {
    func teacherHoverHint(_ title: String, _ detail: String = "") -> some View {
        modifier(TeacherHoverHintModifier(title: title, detail: detail))
    }
}

private struct TeacherHoverTooltipOverlay: View {
    @ObservedObject private var guide = TeacherHoverGuide.shared

    var body: some View {
        GeometryReader { geo in
            if let tip = guide.active, tip.anchor.width > 0 || tip.anchor.height > 0 {
                let placeBelow = tip.anchor.midY < geo.size.height * 0.45
                let clampedX = min(max(132, tip.anchor.midX), max(132, geo.size.width - 132))
                let rawY = placeBelow ? (tip.anchor.maxY + 26) : (tip.anchor.minY - 26)
                let clampedY = min(max(30, rawY), max(30, geo.size.height - 30))

                VStack(alignment: .leading, spacing: 2) {
                    Text(tip.title)
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.goldBright)
                    if !tip.detail.isEmpty {
                        Text(tip.detail)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }
                .padding(.horizontal, 11).padding(.vertical, 6)
                .frame(maxWidth: 264, alignment: .leading)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.16, green: 0.13, blue: 0.11).opacity(0.94), Color(red: 0.10, green: 0.08, blue: 0.07).opacity(0.96)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(StorybookUI.bronzeRim.opacity(0.85), lineWidth: 1.1))
                .shadow(color: .black.opacity(0.42), radius: 10, y: 4)
                .position(x: clampedX, y: clampedY)
                .transition(.opacity.combined(with: .offset(y: placeBelow ? -4 : 4)))
            }
        }
        .allowsHitTesting(false)
    }
}

private struct TeacherStatusMessageText: View {
    @ObservedObject private var guide = TeacherHoverGuide.shared
    let fallback: String

    var body: some View {
        let text: String = {
            if let tip = guide.active {
                return tip.detail.isEmpty ? tip.title : "\(tip.title) · \(tip.detail)"
            }
            return fallback
        }()
        Text(text)
            .lineLimit(1)
            .truncationMode(.tail)
            .animation(.easeOut(duration: 0.14), value: guide.active?.title)
    }
}

/// All game controls belong to this teacher-only window, not the public renderer.
struct MeadowTeacherDashboard:View {
    @ObservedObject var game:MeadowTeacherCoordinator
    @State private var selectingNode=false
    @State private var fullPreview=false
    @State private var decks=false
    var body:some View {
        workspace(fullScreen:false).padding(8).background(GlassBackdrop())
            .fullScreenCover(isPresented:$fullPreview){workspace(fullScreen:true).padding(8).background(GlassBackdrop())}
            .onChange(of:fullPreview){_,value in game.localOutputPreview=value}
            .onChange(of:game.miniGame != nil){_,active in if active {selectingNode=false}}
            // 课件 from the game tab: opening a deck (or importing one) goes on in the book tab.
            .sheet(isPresented:$decks){
                DeckLibraryPanel(session:TeacherSession.shared,onImport:{
                    decks=false
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.5){TeacherSession.shared.bookTabRequest += 1;TeacherSession.shared.importRequest += 1}
                },onClose:{decks=false})
            }
    }
    private var inBattle:Bool {game.campaign?.engine.state.battle != nil}
    private var miniGameActive:Bool {game.miniGame != nil}
    private var targetName:String {game.campaign?.engine.state.units[game.selectedTarget]?.name ?? "选择目标"}
    private func workspace(fullScreen:Bool)->some View {
        VStack(spacing:8){
            HStack(spacing:8){
                Image(systemName:"leaf.fill").font(.system(size:18,weight:.bold)).foregroundStyle(GameTheme.primary).accessibilityLabel("林间旅程 v0.31.1")
                GlassChip(icon:game.externalConnected ? "tv.fill":"ipad.landscape",text:game.externalConnected ? "TV":"本机",tint:game.externalConnected ? .green:GameTheme.muted)
                    .teacherHoverHint(game.externalConnected ? "外接 TV 已连接" : "当前仅本机显示", game.externalConnected ? "学生端正在大屏同步展示画面" : "点击右侧公开窗口或外接投屏即可分屏展示")
                #if targetEnvironment(macCatalyst)
                MacPublicWindowButton(connected:game.externalConnected)
                MacMirrorWarning()
                #else
                IPadPublicScreenButton(session:TeacherSession.shared,connected:game.externalConnected)
                #endif
                if let c=game.campaign,!inBattle {
                    GlassChip(icon:"figure.walk.motion",text:"\(MeadowMovementRules.steps(c.movementRemaining))/\(MeadowMovementRules.steps(c.movementCapacity))")
                    GlassChip(icon:"bitcoinsign.circle.fill",text:"\(c.engine.state.units[c.selectedPlayerID]?.coins ?? 0)",tint:GameTheme.accent)
                }
                if let c=game.campaign {
                    GlassChip(icon:difficultyIcon(c.difficulty),text:c.difficulty.title,tint:difficultyTint(c.difficulty))
                }
                Spacer(minLength:0)
                ClassroomToolbarTools(game:game)
                ToolbarGap()
                Button{fullPreview = !fullScreen}label:{Label(fullScreen ? "退出":"全屏",systemImage:fullScreen ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right")}
                    .teacherHoverHint(fullScreen ? "退出全屏预览" : "全屏预览舞台", "放大查看当前地图或战斗舞台")
                // Everything not used every few minutes in class lives here, grouped; no duplicates of the bar buttons.
                Menu {
                    Section("行程") {
                        Button{game.settings()}label:{Label("新地图",systemImage:"map")}.disabled(game.busy || inBattle)
                        Button{game.openAutoChessSetup()}label:{Label("⚔️ 自走棋大闯关（测试版）",systemImage:"shield.lefthalf.filled")}.disabled(game.busy || inBattle)
                        Button{game.restore()}label:{Label("继续上次行程",systemImage:"arrow.clockwise.circle")}.disabled(game.busy || inBattle)
                        Button{game.openArchives()}label:{Label("存档与历史",systemImage:"archivebox")}.disabled(game.busy)
                        Button{game.operation(.save)}label:{Label("立即保存",systemImage:"square.and.arrow.down")}.disabled(!game.ready || game.busy)
                    }
                    Section("地图") {
                        Button{game.operation(.route)}label:{Label("路线与结算",systemImage:"flag.checkered")}.disabled(!game.ready || game.busy)
                        Button{if let id=game.selectedNode{game.operation(.editNode(id))}}label:{Label("编辑选中地点",systemImage:"pencil")}.disabled(miniGameActive || game.selectedNode==nil || inBattle)
                        Button{if let id=game.selectedNode{game.project(.encounter(id))}}label:{Label("预览选中地点的怪物",systemImage:"eye")}.disabled(miniGameActive || game.selectedNode==nil || inBattle)
                        Menu {
                            ForEach(GameDifficulty.allCases,id:\.self){level in
                                Button{game.setDifficulty(level)}label:{Label(level.title+" · "+level.summary,systemImage:game.campaign?.difficulty==level ? "checkmark.circle.fill":difficultyIcon(level))}
                            }
                        }label:{Label("难度",systemImage:"gauge.with.dots.needle.67percent")}.disabled(game.busy || game.campaign==nil || inBattle || game.campaign?.isCompleted==true)
                    }
                    Section("队伍 PVP") {
                        Button{game.startDuel()}label:{Label("两队开战",systemImage:"figure.fencing")}.disabled(miniGameActive || !game.ready || game.busy || inBattle || game.duelOpponent==nil)
                        Button{game.resetDuels()}label:{Label("重置 PVP 次数",systemImage:"arrow.counterclockwise.circle")}.disabled(game.busy || game.campaign==nil || (game.campaign?.engine.state.pvpPairs ?? []).isEmpty)
                    }
                    Section("工具") {
                        Button{game.openGM()}label:{Label("GM 修改数值",systemImage:"wand.and.stars")}.disabled(game.busy || (!game.autoChess.active && (!game.ready || game.campaign==nil)))
                        Button{game.openHeirloomConsole()}label:{Label("继承装备管理",systemImage:"shield.lefthalf.filled")}.disabled(game.busy)
                        Button{game.openCharacterStudio()}label:{Label("人物形象",systemImage:"person.crop.circle.badge.plus")}.disabled(game.busy)
                        Button{decks=true}label:{Label("课件",systemImage:"rectangle.stack")}
                    }
                    Menu {
                        Button{game.openShortcutEditor()}label:{Label("快捷键",systemImage:"keyboard")}
                        Toggle(isOn:$game.liveMirrorPreferred){Label("教师画面用 GPU 实时显示",systemImage:"display.2")}
                        Toggle(isOn:$game.highFrameRate){Label("地图 60 帧（关：30 帧更省电）",systemImage:"speedometer")}
                        Button{game.openPixelCharacterLab()}label:{Label("像素人物实验室",systemImage:"square.grid.3x3.square")}.disabled(game.busy)
                        Button{game.openVoxelLab()}label:{Label("3D 体素实验室 (Metal)",systemImage:"cube.transparent.fill")}.disabled(game.busy)
                        Button{game.openArtReviewBench()}label:{Label("美术审核台",systemImage:"square.grid.2x2.fill")}.disabled(game.busy)
                    }label:{Label("设置",systemImage:"gearshape")}
                }label:{Label("更多",systemImage:"ellipsis.circle")}
                    .teacherHoverHint("更多功能", "新开行程、存档管理、GM 修改、3D 实验室与设置")
            }.buttonStyle(ToolbarIconStyle()).menuStyle(.button).padding(.horizontal,10).padding(.vertical,6).glassPanel(radius:20,padding:0)
            if game.campaign != nil {
                HStack(spacing:8){
                    if inBattle {
                        Menu {
                            ForEach(battleTargets){u in Button(u.name){game.chooseBattleTarget(u.id)}}
                        }label:{Label(targetName,systemImage:"scope")}
                        .disabled(miniGameActive || !game.ready || game.busy)
                        Menu {
                            let activeUnit=game.campaign?.engine.state.battle?.current.flatMap{game.campaign?.engine.state.units[$0]}
                            let classic:Set<PartyAction>=[.smallPotion,.largePotion,.shieldPotion,.revivalStone]
                            let list=PartyAction.allConsumables.filter{classic.contains($0) || (activeUnit?.inventory[$0.rawValue] ?? 0)>0}
                            ForEach(list,id:\.rawValue){action in
                                let count=activeUnit?.inventory[action.rawValue] ?? 0
                                Button("\(action.title) ×\(count)"){game.battle(action)}.disabled(!game.canUse(action))
                            }
                        }label:{Label("道具",systemImage:"cross.vial.fill")}.disabled(miniGameActive || !game.ready || game.busy)
                        Menu {
                            Button(role:.destructive){game.leaveBattle()}label:{Label("确认撤离战斗（无掉落，怪物留在原地）",systemImage:"figure.walk.departure")}
                        }label:{Label("撤离",systemImage:"figure.walk.departure")}.disabled(miniGameActive || !game.ready || game.busy || game.campaign?.canLeaveBattle != true)
                        Spacer(minLength:0)
                        Button{game.battle(.endTurn)}label:{Label("结束",systemImage:"forward.end.fill")}.buttonStyle(GlassIconButtonStyle(prominent:true)).disabled(miniGameActive || !game.canUse(.endTurn))
                    }else{
                        memberPicker
                        Button{selectingNode.toggle();if selectingNode{game.project(.exploration)}}label:{Label(selectingNode ? "完成":"选点",systemImage:selectingNode ? "checkmark.circle.fill":"mappin.and.ellipse")}
                            .buttonStyle(GlassIconButtonStyle(tint:selectingNode ? .orange:GameTheme.primary)).disabled(miniGameActive || !game.ready || game.busy)
                        if selectingNode {
                            Button{if let id=game.selectedNode{game.operation(.editNode(id))}}label:{Label("修改",systemImage:"pencil")}.disabled(miniGameActive || game.selectedNode==nil)
                        }else{
                            Button{game.operation(.interact)}label:{Label("交互",systemImage:"hand.tap.fill")}.disabled(miniGameActive || !game.ready || game.busy || game.campaign?.isMoving==true)
                            Button{game.operation(.inventory)}label:{Label("行囊",systemImage:"bag.fill")}.disabled(!game.ready || game.busy || game.campaign?.isCompleted != false)
                            Button{game.operation(.shop)}label:{Label("商店",systemImage:"cart.fill")}.disabled(!game.ready || game.busy || game.campaign?.isCompleted != false)
                            Button{game.openTeamConsole()}label:{Label("队伍",systemImage:"person.3.fill")}.disabled(!game.ready || game.busy || game.campaign?.isCompleted != false)
                        }
                        Spacer(minLength:0)
                        if miniGameActive {
                            Label("小游戏进行中，地图已锁定",systemImage:"lock.fill").font(.caption.bold()).foregroundStyle(.orange)
                        }
                        Button{game.operation(.refill)}label:{Label("补充",systemImage:"bolt.fill")}.disabled(miniGameActive || !game.ready || game.busy)
                        Button{game.operation(.pauseOrResume)}label:{Label(game.campaign?.isMoving==true ? "暂停":"出发",systemImage:game.campaign?.isMoving==true ? "pause.fill":"play.fill")}
                            .buttonStyle(GlassIconButtonStyle(prominent:true)).disabled(miniGameActive || !game.ready || game.busy)
                    }
                }.buttonStyle(GlassIconButtonStyle()).menuStyle(.button).padding(.horizontal,10).padding(.vertical,6).glassPanel(radius:20,padding:0)
            }
            HStack(spacing:8){
            ZStack {
                if (game.renderer != nil || game.autoChess.active) && (fullScreen || !fullPreview) {
                    TeacherGamePreview(game:game,selectingNode:selectingNode)
                }else if game.campaign==nil {
                    VStack(spacing:22){
                        Image(systemName:"leaf.circle.fill").font(.system(size:64)).foregroundStyle(.white.opacity(0.9))
                        HStack(spacing:16){
                            Button{game.settings()}label:{Label("新地图",systemImage:"map.fill")}.buttonStyle(GlassIconButtonStyle(prominent:true))
                            Button{game.openAutoChessSetup()}label:{Label("⚔️ 自走棋（测试版）",systemImage:"shield.lefthalf.filled")}.buttonStyle(GlassIconButtonStyle(tint:.orange,prominent:true))
                            Button{game.restore()}label:{Label("继续",systemImage:"arrow.clockwise.circle.fill")}.buttonStyle(GlassIconButtonStyle(tint:.white))
                            Button{game.openCharacterStudio()}label:{Label("形象",systemImage:"person.crop.circle.badge.plus")}.buttonStyle(GlassIconButtonStyle(tint:.white))
                            Button{game.openHeirloomConsole()}label:{Label("传承",systemImage:"shield.lefthalf.filled")}.buttonStyle(GlassIconButtonStyle(tint:.white))
                            Button{game.openPixelCharacterLab()}label:{Label("像素人物",systemImage:"square.grid.3x3.square")}.buttonStyle(GlassIconButtonStyle(tint:.white))
                            Button{game.openVoxelLab()}label:{Label("3D 体素",systemImage:"cube.transparent.fill")}.buttonStyle(GlassIconButtonStyle(tint:.cyan))
                            Button{game.openArtReviewBench()}label:{Label("美术审核台",systemImage:"square.grid.2x2.fill")}.buttonStyle(GlassIconButtonStyle(tint:.mint))
                        }.scaleEffect(1.22)
                    }
                }else{Color.black}
                if game.surface == .book {
                    VStack(spacing:14){
                        Image(systemName:"book.pages.fill").font(.system(size:44))
                        Text("TV 正在显示绘本").font(.headline)
                        Button{TeacherSession.shared.concealNotes();game.project(.exploration)}label:{Label("切回游戏",systemImage:"gamecontroller.fill")}
                            .buttonStyle(GlassIconButtonStyle(prominent:true)).scaleEffect(1.2)
                    }.foregroundStyle(.white).padding(28).background(.black.opacity(0.55),in:RoundedRectangle(cornerRadius:22,style:.continuous))
                }else if !inBattle,game.surface != .exploration,!miniGameActive,!game.autoChess.active {
                    VStack{HStack{Spacer();Button{game.project(.exploration)}label:{Label("地图",systemImage:"map")}.buttonStyle(GlassIconButtonStyle(tint:.white)).padding(12)};Spacer()}
                }
            // minWidth 0: the preview gives up width to the docked answer panel.
            }.frame(minWidth:0,maxWidth:.infinity,minHeight:0,maxHeight:.infinity).background(.black).clipShape(RoundedRectangle(cornerRadius:18,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:18,style:.continuous).stroke(.white.opacity(0.5),lineWidth:1))
            // The question's answer panel, beside the preview (the full-screen copy shows it when it is up).
            if fullScreen == fullPreview {QuizDock(game:game,book:false)}
            }
            MiniGameBar(game:game)
            if game.autoChess.active {
                if game.autoChess.wheelOpen {
                    AutoChessWheelTeacherPanel(autoChess:game.autoChess).zIndex(2)
                }else{
                    if !miniGameActive {
                        AutoChessTeacherBattleBar(
                            game:game,
                            autoChess:game.autoChess,
                            onGoBook:{TeacherSession.shared.bookTabRequest += 1},
                            onStartMiniGame:{kind in game.startMiniGame(kind)}
                        )
                    }
                    TeacherBookGrantBar(game:game,draft:game.grantDraft).zIndex(1)
                }
            }else if game.campaign != nil {
                TeacherBookGrantBar(game:game,draft:game.grantDraft).zIndex(1)
            }
            HStack(spacing:8){
                Image(systemName:selectingNode && !inBattle ? "mappin.and.ellipse":(inBattle ? "hand.point.up.left.fill":"info.circle")).foregroundStyle(GameTheme.primary)
                TeacherStatusMessageText(fallback: selectingNode && !inBattle ? "点建筑选取地点":(game.autoChess.active && !miniGameActive ? game.autoChess.statusMessage:"\(game.message)"))
                Spacer(minLength:0)
                if let c=game.campaign,c.completionGoalMet,!c.isCompleted,!inBattle,!miniGameActive {
                    Button{game.startMiniGame(.tower)}label:{Label("开启 10 分钟无尽试炼塔！",systemImage:"flame.circle.fill")}
                        .buttonStyle(GlassIconButtonStyle(tint:.orange,prominent:true))
                }
            }.font(.caption).foregroundStyle(GameTheme.muted).padding(.horizontal,14).frame(height:34).glassPanel(radius:15,padding:0)
        }.foregroundStyle(GameTheme.ink).background(GlassBackdrop())
            .coordinateSpace(name:"teacherDashboard")
            .overlay(TeacherHoverTooltipOverlay())
    }
    /// Members grouped by team: picking someone of another team switches the walking party (the other team's road is parked).
    private var memberPicker:some View {
        let c=game.campaign,teams=c?.engine.state.teams ?? [],players=c?.engine.state.players ?? []
        let current=c?.engine.state.units[c?.selectedPlayerID ?? ""]
        return Menu {
            ForEach(teams){team in
                let members=players.filter{$0.teamID==team.id}
                if !members.isEmpty {
                    Section(team.name+(c?.parkedTravels[team.id] != nil ? " · 路上":"")) {
                        ForEach(members){u in
                            Button{game.select(u.id)}label:{Label(u.name,systemImage:u.id==current?.id ? "checkmark.circle.fill":(u.isAlive ? "person.fill":"person.slash"))}
                        }
                    }
                }
            }
        }label:{Label(current.map{$0.name.components(separatedBy:" · ").first ?? $0.name} ?? "成员",systemImage:teams.count>1 ? "person.2.fill":"person.fill")}
        .disabled(!game.ready || game.busy)
    }
    private func difficultyIcon(_ level:GameDifficulty)->String {
        switch level {case .easy:return "leaf";case .normal:return "shield.lefthalf.filled";case .hard:return "flame";case .nightmare:return "bolt.trianglebadge.exclamationmark"}
    }
    private func difficultyTint(_ level:GameDifficulty)->Color {
        switch level {case .easy:return .green;case .normal:return GameTheme.primary;case .hard:return .orange;case .nightmare:return .red}
    }
    private var battleTargets:[GameUnit] {
        guard let c=game.campaign else{return []}
        return c.engine.state.units.values.filter{$0.kind == .player || c.engine.state.battle?.queue.contains($0.id)==true}.sorted{$0.id<$1.id}
    }
}

private struct TeacherGamePreview:View {
    @ObservedObject var game:MeadowTeacherCoordinator
    let selectingNode:Bool
    @ObservedObject private var dropTargets=BookDropTargets.shared
    @State private var previewID=UUID()
    var body:some View {
        PublicSurface(model:TeacherSession.shared.display,game:game,teacherPreview:true)
            .overlay {
                if game.miniGame == nil && !game.autoChess.active {
                    MeadowTeacherMapInput(canBegin:game.canBeginMapGesture,canTap:game.canTapCanvas,
                        tap:{game.canvasTap($0,selectingNode:selectingNode)},
                        pan:game.canvasPan,zoom:{game.canvasZoom($0,anchor:$1)},hover:game.canvasHover)
                } else if game.miniGame == nil && game.autoChess.active && !game.autoChess.wheelOpen && !game.autoChess.marchActive && !game.autoChess.showSettlement && game.autoChess.engine?.state.activeBattle == nil && !dropTargets.isDragging {
                    MeadowTeacherMapInput(
                        canBegin: { _ in !game.modalOpen },
                        canTap: { _ in !game.modalOpen },
                        tap: { pt in handleAutoChessMapTap(at: pt) },
                        pan: { delta in game.autoChess.panMap(byCanvasDelta: delta) },
                        zoom: { scale, anchor in game.autoChess.zoomMap(byScale: scale, anchor: anchor) },
                        hover: { _ in }
                    )
                }
            }
            .overlay {
                if game.miniGame == nil && game.autoChess.active && !game.autoChess.wheelOpen && !game.autoChess.marchActive && !game.autoChess.showSettlement && game.autoChess.engine?.state.activeBattle == nil {
                    AutoChessMapTeacherOverlay(game: game, autoChess: game.autoChess)
                }
            }
            .overlay{if dropTargets.isDragging,game.surface != .book,game.miniGame == nil,game.campaign?.engine.state.battle != nil {GameDropTargetOverlay(game:game)}}
            .overlay{if dropTargets.isDragging,game.autoChess.active,game.surface != .book {AutoChessGameDropTargetOverlay(game:game)}}
            .overlay{MiniGameTapLayer(game:game)}
            .overlay{if let mini=game.miniGame,mini.kind == .tower,mini.tower?.finished == true {TrialTowerSettlementTeacherOverlay(game:game,model:mini)}}
            .overlay{QuizCardDragLayer(game:game)}
            .overlay{QuizRevealTapCatcher(game:game)}
            .overlay{LaserCapture(laser:game.laser)}
            .onAppear{game.previewVisibility(previewID,visible:true)}
            .onDisappear{game.previewVisibility(previewID,visible:false);game.canvasHover(nil)}
    }

    /// Direct click hit-testing on 1280×720 Auto-Chess 3D World Map (roster strip, fork rings, 3D heroes, landmarks).
    private func handleAutoChessMapTap(at pt: CGPoint) {
        let ac = game.autoChess
        guard let eng = ac.engine else { return }
        let state = eng.state
        let topology = AutoChessWorldTopology.build(config: state.config, board: state.mapBoard)
        let elevMap = AutoChessVoxelElevationMap.cached(for: topology)
        let cam = ac.lastRenderedMapCamera

        // 1. Bottom hero roster strip click -> select student & glide camera onto their 3D hero!
        if pt.y >= 605, !state.heroes.isEmpty {
            let count = state.heroes.count
            let idx = max(0, min(count - 1, Int(((pt.x - 12.0) / (1256.0 / CGFloat(count))))))
            let hero = state.heroes[idx]
            game.grantRecipientsCustomized = true
            game.grantDraft.recipients = [hero.id]
            ac.selectedMapHeroID = hero.id
            ac.selectedMapTeamIndex = state.config.mode.isTeamMode ? hero.teamIndex : 0
            if let nid = state.mapBoard?.teamProgress[hero.teamIndex]?.currentNodeID,
               let nw = elevMap.nodeByID[nid] {
                ac.focusMap(onWorldXY: nw.pos)
            }
            ac.activeMapPopover = .hero(studentID: hero.id, teamIndex: hero.teamIndex)
            return
        }

        // 2. Fork choice node/badge click -> immediately pick that branch! (Only when fork is visually active)
        let activeForkPair: (teamIndex: Int, choices: [Int])? = {
            if let seq = ac.mapTurnSequence {
                if case .awaitingFork = seq.phase, !seq.awaitingForkNodeIDs.isEmpty {
                    return (seq.teamIndex, seq.awaitingForkNodeIDs)
                }
                return nil
            }
            if let ft = state.mapBoard?.teamProgress.values.first(where: { $0.pendingBranchChoices.count >= 2 }) {
                return (ft.teamIndex, ft.pendingBranchChoices)
            }
            return nil
        }()
        if let fork = activeForkPair {
            for cid in fork.choices {
                if let wp = elevMap.nodeWorldPoint(nodeID: cid) {
                    let nodePt = cam.worldToScreen(wp)
                    let badgePt = cam.worldToScreen(wp + SIMD3<Float>(0, 2.35, 3.8))
                    if hypot(pt.x - nodePt.x, pt.y - nodePt.y) <= 54 || hypot(pt.x - badgePt.x, pt.y - badgePt.y) <= 54 {
                        ac.activeMapPopover = nil
                        ac.chooseExpeditionBranch(teamIndex: fork.teamIndex, targetNodeID: cid)
                        return
                    }
                }
            }
        }

        // 3. Direct 3D Hero click -> select student/team + golden halo + quick-action bar!
        let actors = AutoChessWorldSquadOverlay.computeHeroActors(
            autoChess: ac, topology: topology, elevationMap: elevMap, state: state, now: Date()
        )
        let heroHit = actors.compactMap { actor -> (VoxelMapHeroActor, CGFloat)? in
            let sp = cam.worldToScreen(actor.worldPosition + SIMD3<Float>(0, 0, 1.1))
            let d = hypot(pt.x - sp.x, pt.y - sp.y)
            return d <= 30 ? (actor, d) : nil
        }.min { $0.1 < $1.1 }
        if let (hitActor, _) = heroHit, let hero = state.heroes.first(where: { $0.id == hitActor.id }) {
            game.grantRecipientsCustomized = true
            game.grantDraft.recipients = [hero.id]
            ac.selectedMapHeroID = hero.id
            ac.selectedMapTeamIndex = state.config.mode.isTeamMode ? hero.teamIndex : 0
            ac.activeMapPopover = .hero(studentID: hero.id, teamIndex: hero.teamIndex)
            return
        }

        // 4. Landmark / Node click -> team roll / battle gate / wonder preview!
        if let board = state.mapBoard {
            let nodeHit = board.nodes.compactMap { node -> (AutoChessMapNode, CGFloat)? in
                guard let wp = elevMap.nodeWorldPoint(nodeID: node.id) else { return nil }
                let sp = cam.worldToScreen(wp + SIMD3<Float>(0, 1.8, 1.6))
                let d = hypot(pt.x - sp.x, pt.y - sp.y)
                return d <= 46 ? (node, d) : nil
            }.min { $0.1 < $1.1 }

            if let (node, _) = nodeHit {
                if let prog = board.teamProgress.values.first(where: { $0.currentNodeID == node.id }) {
                    ac.selectedMapTeamIndex = prog.teamIndex
                    ac.activeMapPopover = .teamNode(teamIndex: prog.teamIndex, nodeID: node.id)
                } else {
                    ac.activeMapPopover = .landmark(nodeID: node.id)
                }
                return
            }
        }

        // 5. Empty ground click -> dismiss popover
        ac.dismissMapPopover()
    }
}

/// Teacher-only interactive overlay on top of the 3D Voxel World Map (never mirrored to external TV!).
private struct AutoChessMapTeacherOverlay: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var autoChess: AutoChessCoordinator

    var body: some View {
        GeometryReader { geo in
            let rect = ClassroomCanvas.fitted(in: geo.size)
            let scale = rect.width / ClassroomCanvas.size.width

            ZStack(alignment: .topLeading) {
                // Top-right icon-only camera controls (Overview toggle + Re-center)
                HStack(spacing: 6) {
                    if simd_length(autoChess.mapCameraPanOffset) > 1.0 || abs(autoChess.mapCameraDistance - AutoChessVoxelCamera.defaultCloseDistance) > 4.0 {
                        Button {
                            autoChess.resetMapCamera()
                        } label: {
                            Image(systemName: "scope")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(Color.black.opacity(0.68), in: Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .teacherHoverHint("回正视角", "重置缩放并聚焦回当前行动队伍")
                    }
                    Button {
                        autoChess.toggleMapOverview()
                    } label: {
                        Image(systemName: autoChess.mapCameraOverview ? "location.fill" : "map.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(autoChess.mapCameraOverview ? Color.yellow : .white)
                            .frame(width: 30, height: 30)
                            .background(Color.black.opacity(0.68), in: Circle())
                            .overlay(Circle().stroke(autoChess.mapCameraOverview ? Color.yellow.opacity(0.88) : Color.white.opacity(0.35), lineWidth: 1.2))
                    }
                    .buttonStyle(.plain)
                    .teacherHoverHint(autoChess.mapCameraOverview ? "返回近景" : "全景俯瞰", "拉远查看整张探险地图与岔路分布")
                }
                .padding(.top, 14)
                .padding(.trailing, 14)
                .frame(width: rect.width, height: rect.height, alignment: .topTrailing)
                .position(x: rect.midX, y: rect.midY)

                // Compact floating quick-control card right above clicked hero or landmark
                if let pop = autoChess.activeMapPopover, let eng = autoChess.engine {
                    quickPopover(pop: pop, engine: eng, rect: rect, scale: scale)
                }
            }
        }
    }

    @ViewBuilder
    private func quickPopover(pop: AutoChessMapControlPopover, engine eng: AutoChessEngine, rect: CGRect, scale: CGFloat) -> some View {
        let state = eng.state
        let topology = AutoChessWorldTopology.build(config: state.config, board: state.mapBoard)
        let elevMap = AutoChessVoxelElevationMap.cached(for: topology)
        let cam = autoChess.lastRenderedMapCamera

        switch pop {
        case .hero(let studentID, let teamIndex):
            if let hero = state.heroes.first(where: { $0.id == studentID }) {
                let nodeID = state.mapBoard?.teamProgress[teamIndex]?.currentNodeID
                let baseWP = nodeID.flatMap { elevMap.nodeWorldPoint(nodeID: $0) } ?? SIMD3(0, 0, 0)
                let sp = cam.worldToScreen(baseWP + SIMD3<Float>(0, 0, 3.8))
                let px = max(rect.minX + 120, min(rect.maxX - 120, rect.minX + sp.x * scale))
                let py = max(rect.minY + 95, min(rect.maxY - 120, rect.minY + (sp.y - 38) * scale))
                let ap = state.mapBoard?.teamProgress[teamIndex]?.actionPoints ?? 0
                let isTeam = state.config.mode.isTeamMode
                let tColor = isTeam ? AutoChessTeamTheme.color(for: teamIndex) : GameTheme.primary

                HStack(spacing: 6) {
                    Text(hero.name)
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Button {
                        autoChess.grantManual(studentIDs: [hero.id], score: 1, batteries: 0)
                        game.revision += 1
                    } label: {
                        Text("⭐+1").font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 4)
                            .background(Color.orange, in: Capsule()).foregroundStyle(.white)
                    }.buttonStyle(.plain)
                    Button {
                        autoChess.grantManual(studentIDs: [hero.id], score: 0, batteries: 1)
                        game.revision += 1
                    } label: {
                        Text("⚡+1").font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 4)
                            .background(Color.cyan, in: Capsule()).foregroundStyle(.black)
                    }.buttonStyle(.plain)
                    if ap > 0 && !autoChess.isMapWalking {
                        Button {
                            autoChess.rollExpeditionDice(forTeam: teamIndex)
                        } label: {
                            Text("🎲 ×\(ap)").font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 4)
                                .background(tColor, in: Capsule()).foregroundStyle(.white)
                        }.buttonStyle(.plain)
                    }
                    if isTeam {
                        Button {
                            let ids = state.heroes.filter { $0.teamIndex == teamIndex }.map(\.id)
                            game.grantRecipientsCustomized = true
                            game.grantDraft.recipients = Set(ids)
                        } label: {
                            Text("全队").font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 4)
                                .background(Color.white.opacity(0.22), in: Capsule()).foregroundStyle(.white)
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.black.opacity(0.84), in: Capsule())
                .overlay(Capsule().stroke(Color.yellow, lineWidth: 1.4))
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
                .position(x: px, y: py)
            }

        case .teamNode(let teamIndex, let nodeID):
            if let wp = elevMap.nodeWorldPoint(nodeID: nodeID) {
                let sp = cam.worldToScreen(wp + SIMD3<Float>(0, 2.0, 4.6))
                let px = max(rect.minX + 110, min(rect.maxX - 110, rect.minX + sp.x * scale))
                let py = max(rect.minY + 95, min(rect.maxY - 120, rect.minY + (sp.y - 34) * scale))
                let ap = state.mapBoard?.teamProgress[teamIndex]?.actionPoints ?? 0
                let isTeam = state.config.mode.isTeamMode
                let tColor = isTeam ? AutoChessTeamTheme.color(for: teamIndex) : Color.teal

                HStack(spacing: 6) {
                    Text(isTeam ? AutoChessTeamTheme.name(for: teamIndex) : "全班")
                        .font(.caption.bold()).foregroundStyle(.white)
                    Button {
                        autoChess.rollExpeditionDice(forTeam: teamIndex)
                    } label: {
                        Text("🎲 ×\(ap)").font(.caption2.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                            .background(ap > 0 ? tColor : Color.gray, in: Capsule()).foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(ap <= 0 || autoChess.isMapWalking)
                    Button {
                        let ids = state.heroes.filter { !isTeam || $0.teamIndex == teamIndex }.map(\.id)
                        game.grantRecipientsCustomized = true
                        game.grantDraft.recipients = Set(ids)
                    } label: {
                        Text("选全队").font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 4)
                            .background(Color.white.opacity(0.22), in: Capsule()).foregroundStyle(.white)
                    }.buttonStyle(.plain)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.black.opacity(0.84), in: Capsule())
                .overlay(Capsule().stroke(tColor, lineWidth: 1.4))
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
                .position(x: px, y: py)
            }

        case .landmark(let nodeID):
            if let node = state.mapBoard?.nodes.first(where: { $0.id == nodeID }),
               let wp = elevMap.nodeWorldPoint(nodeID: nodeID) {
                let sp = cam.worldToScreen(wp + SIMD3<Float>(0, 2.0, 5.2))
                let px = max(rect.minX + 100, min(rect.maxX - 100, rect.minX + sp.x * scale))
                let py = max(rect.minY + 95, min(rect.maxY - 120, rect.minY + (sp.y - 30) * scale))
                let activeTeam: Int = {
                    if let st = autoChess.selectedMapTeamIndex, state.mapBoard?.teamProgress[st] != nil { return st }
                    return state.mapBoard?.activeTurnTeamIndex ?? 0
                }()
                let activeProg = state.mapBoard?.teamProgress[activeTeam]
                let curNode = activeProg.flatMap { p in state.mapBoard?.nodes.first(where: { $0.id == p.currentNodeID }) }
                let isAdjacent = curNode?.nextIDs.contains(node.id) == true
                let canWalkToward = isAdjacent && (activeProg?.actionPoints ?? 0) > 0 && !autoChess.isMapWalking && (state.mapBoard?.readyForBattle != true)
                let tColor = state.config.mode.isTeamMode ? AutoChessTeamTheme.color(for: activeTeam) : Color.teal

                HStack(spacing: 6) {
                    StorybookMapNodeIcon(kind: node.kind, size: 18)
                    Text(node.kind.microTitle)
                        .font(.caption.bold()).foregroundStyle(.white).lineLimit(1)
                    if canWalkToward {
                        Button {
                            autoChess.activeMapPopover = nil
                            autoChess.rollExpeditionDice(forTeam: activeTeam, preferredFirstNodeID: node.id)
                        } label: {
                            Text("🎲 走这边").font(.caption2.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                                .background(tColor, in: Capsule()).foregroundStyle(.white)
                        }.buttonStyle(.plain)
                        .teacherHoverHint("朝该地标掷骰", "优先迈向该节点并自动按骰点前进")
                    } else if node.kind.isBattleGate {
                        Button {
                            autoChess.activeMapPopover = nil
                            autoChess.enterBattle(stage: state.currentStage)
                        } label: {
                            Text("⚔️ 开战").font(.caption2.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Color.red, in: Capsule()).foregroundStyle(.white)
                        }.buttonStyle(.plain)
                        .teacherHoverHint("直接开战", "跳过剩余步数，立即进入本关演武战场")
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.black.opacity(0.84), in: Capsule())
                .overlay(Capsule().stroke(canWalkToward ? MiniGamePalette.goldBright : Color.white.opacity(0.45), lineWidth: 1.4))
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
                .position(x: px, y: py)
            }
        }
    }
}

private struct GameDropTargetOverlay:View {
    @ObservedObject var game:MeadowTeacherCoordinator
    @ObservedObject private var targets=BookDropTargets.shared
    @State private var localRects:[String:CGRect]=[:]
    private func sync(_ size:CGSize,_ origin:CGPoint) {
        let fitted=ClassroomCanvas.fitted(in:size)
        guard fitted.width>0 else{localRects=[:];targets.setAllFrames([:],source:.game);return}
        let scale=fitted.width/ClassroomCanvas.size.width
        let raw=game.renderer?.classroomPlayerDropFrames(role:.teacher) ?? [:]
        var nextLocal:[String:CGRect]=[:],nextGlobal:[String:CGRect]=[:]
        for (id,r) in raw {
            let local=CGRect(x:fitted.minX+r.minX*scale,y:fitted.minY+r.minY*scale,width:r.width*scale,height:r.height*scale)
            nextLocal[id]=local
            nextGlobal[id]=local.offsetBy(dx:origin.x,dy:origin.y)
        }
        localRects=nextLocal
        targets.setAllFrames(nextGlobal,source:.game)
    }
    var body:some View {
        GeometryReader { g in
            let origin=g.frame(in:.global).origin
            ZStack(alignment:.topLeading) {
                ForEach(Array(localRects.keys.sorted()),id:\.self) { id in
                    if let rect=localRects[id] {
                        let hovered = targets.hover == id
                        RoundedRectangle(cornerRadius:8,style:.continuous)
                            .stroke(hovered ? Color(red:1.0,green:0.84,blue:0.36):.white.opacity(0.45),lineWidth:hovered ? 3:1.5)
                            .background(RoundedRectangle(cornerRadius:8,style:.continuous).fill(hovered ? Color(red:1.0,green:0.84,blue:0.36).opacity(0.18):.clear))
                            .frame(width:rect.width,height:rect.height)
                            .position(x:rect.midX,y:rect.midY)
                            .shadow(color:hovered ? Color(red:1.0,green:0.84,blue:0.36).opacity(0.85):.clear,radius:8)
                    }
                }
            }
            .onAppear{sync(g.size,origin)}
            .onChange(of:g.frame(in:.global)){_,frame in sync(frame.size,frame.origin)}
            .onChange(of:game.revision){_,_ in sync(g.size,origin)}
            .onDisappear{targets.setAllFrames([:],source:.game)}
        }.allowsHitTesting(false)
    }
}

/// Bottom row of glowing hero drop badges that appears while dragging ⭐ / ⚡ from `TeacherBookGrantBar` in Auto-Chess mode.
private struct AutoChessGameDropTargetOverlay:View {
    @ObservedObject var game:MeadowTeacherCoordinator
    @ObservedObject private var targets=BookDropTargets.shared
    var body:some View {
        if let state=game.autoChess.engine?.state {
            let heroes = state.heroes.sorted { a, b in
                let sa = game.seatNumber(a.id), sb = game.seatNumber(b.id)
                return sa == sb ? a.id < b.id : sa < sb
            }
            VStack {
                Spacer()
                HStack(spacing:10) {
                    ForEach(Array(heroes.enumerated()), id:\.element.id) { idx, hero in
                        let hovered = targets.hover == hero.id
                        let teamColor = state.config.mode.isTeamMode
                            ? AutoChessTeamTheme.color(for: hero.teamIndex)
                            : MiniGamePalette.side(idx)
                        HStack(spacing:6) {
                            Text("\(game.seatNumber(hero.id))")
                                .font(.system(size:12,weight:.heavy,design:.rounded))
                                .foregroundStyle(.white)
                                .frame(width:22,height:22)
                                .background(teamColor, in: Circle())
                            VStack(alignment:.leading,spacing:1) {
                                Text(hero.name)
                                    .font(.system(size:13,weight:.bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("\(hero.personalScore)分 · \(hero.star)★ · ⚡\(hero.batteries)")
                                    .font(.system(size:10,weight:.heavy,design:.rounded))
                                    .foregroundStyle(Color(red:1.0,green:0.88,blue:0.42))
                                    .monospacedDigit()
                            }
                        }
                        .padding(.horizontal,12).padding(.vertical,8)
                        .background(
                            (hovered ? teamColor.opacity(0.88) : Color.black.opacity(0.76)),
                            in: RoundedRectangle(cornerRadius:14,style:.continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius:14,style:.continuous)
                                .stroke(hovered ? Color(red:1.0,green:0.88,blue:0.38) : teamColor.opacity(0.8), lineWidth:hovered ? 3 : 1.5)
                        )
                        .scaleEffect(hovered ? 1.09 : 1.0)
                        .shadow(color:hovered ? Color.yellow.opacity(0.7) : .black.opacity(0.35), radius:hovered ? 10 : 4, y:2)
                        .background(
                            GeometryReader { g in
                                Color.clear
                                    .onAppear { targets.setFrame(g.frame(in:.global), for: hero.id, source: .game) }
                                    .onChange(of: g.frame(in:.global)) { _, rect in
                                        targets.setFrame(rect, for: hero.id, source: .game)
                                    }
                                    .onDisappear { targets.setFrame(nil, for: hero.id, source: .game) }
                            }
                        )
                        .animation(.spring(response:0.18,dampingFraction:0.72), value: hovered)
                    }
                }
                .padding(.horizontal,16).padding(.bottom,18)
            }
            .allowsHitTesting(false)
            .onDisappear { targets.setAllFrames([:], source: .game) }
        }
    }
}
