import SwiftUI
import UIKit
import ClassroomGameCore

/// What the picture-book grant bar is about to hand out. Kept on the coordinator so the G shortcut grants exactly
/// what the fields show to whoever is ticked.
@MainActor final class BookGrantDraft:ObservableObject {
    @Published var recipients=Set<String>()
    @Published var steps="1"
    @Published var coins="10"
    @Published var score="1"
    /// Auto-Chess shield-break energy charge (`⚡ 破盾充能`, 0–3 cap), kept independent from legacy movement steps.
    @Published var acEnergy="1"
    /// Digits only (full-width digits from a Chinese keyboard count too); empty means 0.
    static func amount(_ text:String)->Int {
        let digits=text.unicodeScalars.compactMap{s->Character? in
            if ("0"..."9").contains(s) {return Character(s)}
            if (0xFF10...0xFF19).contains(s.value) {return Character(UnicodeScalar(s.value-0xFF10+48)!)}
            return nil
        }
        return min(99999,Int(String(digits)) ?? 0)
    }
}

extension MeadowTeacherCoordinator {
    /// Grant the draft's movement steps and coins to the ticked players (G on the book page, or the 发放 button).
    func grantFromDraft() {
        // Commit whatever a focused field still holds before reading it.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
        DispatchQueue.main.async { [self] in
            if autoChess.active {
                grantAutoChessScoreFromDraft()
                return
            }
            let ids=(campaign?.engine.state.players ?? []).map(\.id).filter{grantDraft.recipients.contains($0)}
            grantBookPlayers(ids,movement:BookGrantDraft.amount(grantDraft.steps),coins:BookGrantDraft.amount(grantDraft.coins),score:BookGrantDraft.amount(grantDraft.score))
        }
    }

    /// Auto-Chess: grant ⭐ 积分 (drives score + star XP + egg hatching) to ticked recipients.
    func grantAutoChessScoreFromDraft() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
        DispatchQueue.main.async { [self] in
            let ids = grantTargets
            guard !ids.isEmpty else { message = "请先勾选发放对象（按 1–7 或点人数圆点）。"; return }
            let pts = BookGrantDraft.amount(grantDraft.score)
            guard pts > 0 else { message = "积分数量为 0，未发放。"; return }
            autoChess.grantManual(studentIDs: ids, score: pts, batteries: 0)
            message = autoChess.statusMessage
            revision += 1
        }
    }

    /// Auto-Chess: grant ⚡ 破盾充能 (0–3 cap, +60% Boss shield-break burst per charge) to ticked recipients.
    func grantAutoChessEnergyFromDraft() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
        DispatchQueue.main.async { [self] in
            let ids = grantTargets
            guard !ids.isEmpty else { message = "请先勾选发放对象（按 1–7 或点人数圆点）。"; return }
            let energy = BookGrantDraft.amount(grantDraft.acEnergy)
            guard energy > 0 else { message = "破盾充能数量为 0，未发放。"; return }
            autoChess.grantManual(studentIDs: ids, score: 0, batteries: energy)
            message = autoChess.statusMessage
            revision += 1
        }
    }
}

struct TeacherBookGrantBar:View {
    @ObservedObject var game:MeadowTeacherCoordinator
    @ObservedObject var draft:BookGrantDraft
    var prepare:()->Void={}
    @State private var picking=false
    enum Box {case steps,coins,score,acEnergy}
    /// A box's amount dropped on one player's card: only that player gets it (ticked recipients are left alone).
    private func dropGrant(_ id:String,_ box:Box) {
        prepare()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
        // Read the box after the field has committed what it still holds.
        DispatchQueue.main.async {
            let text:String = switch box {
                case .steps: draft.steps
                case .coins: draft.coins
                case .score: draft.score
                case .acEnergy: draft.acEnergy
            }
            let amount=BookGrantDraft.amount(text)
            if game.autoChess.active {
                game.autoChess.grantManual(
                    studentIDs: [id],
                    score: box == .score ? amount : 0,
                    batteries: box == .acEnergy ? amount : 0
                )
                game.message = game.autoChess.statusMessage
                game.revision += 1
                return
            }
            game.grantBookPlayers([id],movement:box == .steps ? amount:0,coins:box == .coins ? amount:0,score:box == .score ? amount:0)
        }
    }
    private var isAC:Bool {game.autoChess.active}
    private var players:[GameUnit] {
        isAC ? game.seatOrderedPlayers : (game.campaign?.engine.state.players ?? [])
    }
    private var teams:[GameTeam] {
        let all = isAC ? (game.autoChess.makeMiniGameBridgeState()?.teams ?? []) : (game.campaign?.engine.state.teams ?? [])
        return all.filter{t in players.contains{$0.teamID==t.id}}
    }
    private var selected:[String] {players.map(\.id).filter{draft.recipients.contains($0)}}
    var body:some View {
        HStack(spacing:8){
            // A popover (not a menu) so several people / a whole group can be ticked before it is closed.
            // One dot per player in seat order (the numbers the keys use); lit = will receive.
            Button{prepare();picking=true}label:{
                Label{
                    HStack(spacing:3){
                        ForEach(players.sorted{game.seatNumber($0.id)<game.seatNumber($1.id)},id:\.id){u in
                            let on=draft.recipients.contains(u.id)
                            Circle().fill(on ? GameTheme.primary:GameTheme.muted.opacity(0.22)).frame(width:7.5,height:7.5)
                                .overlay(Circle().stroke(GameTheme.primary.opacity(on ? 0:0.35),lineWidth:0.8))
                        }
                    }.frame(height:11)
                }icon:{Image(systemName:"person.2.fill")}
            }
            .accessibilityLabel("发放对象：已选 \(selected.count) 人")
            .teacherHoverHint("选择发放对象", "点击打开名单多选或改座号，也可用数字键 1–7 勾选")
                #if targetEnvironment(macCatalyst)
                // A popover here shows up empty on the Mac (as the word card did): a sheet there instead.
                .sheet(isPresented:$picking){
                    recipientPicker.padding(.top,8).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top).background(GlassBackdrop())
                        .presentationDetents([.medium])
                }
                #else
                .popover(isPresented:$picking,arrowEdge:.bottom){recipientPicker}
                #endif
            // Drag the icon onto a player's card in the preview to give that player the amount in the box.
            if isAC {
                // Inline 1-tap Team & Student selection chips (no modal popup needed in class; synced with 3D map clicks!)
                if let eng = game.autoChess.engine {
                    let isTeam = eng.state.config.mode.isTeamMode
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            let allIDs = Set(players.map(\.id))
                            let allOn = !allIDs.isEmpty && draft.recipients == allIDs
                            Button {
                                prepare()
                                game.grantRecipientsCustomized = true
                                draft.recipients = allOn ? [] : allIDs
                                game.autoChess.selectedMapHeroID = nil
                                game.autoChess.selectedMapTeamIndex = nil
                            } label: {
                                Text("全")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 7).frame(height: 28)
                                    .background(allOn ? GameTheme.primary : Color.white.opacity(0.65), in: Capsule())
                                    .foregroundStyle(allOn ? .white : GameTheme.ink)
                            }.buttonStyle(.plain)

                            if isTeam {
                                ForEach(eng.activeTeamIndices, id: \.self) { tIdx in
                                    let tMembers = Set(eng.state.heroes.filter { $0.teamIndex == tIdx }.map(\.id))
                                    let tOn = !tMembers.isEmpty && tMembers.isSubset(of: draft.recipients)
                                    let tColor = AutoChessTeamTheme.color(for: tIdx)
                                    Button {
                                        prepare()
                                        game.grantRecipientsCustomized = true
                                        if tOn { draft.recipients.subtract(tMembers) }
                                        else { draft.recipients.formUnion(tMembers) }
                                        game.autoChess.selectedMapTeamIndex = tIdx
                                        game.autoChess.selectedMapHeroID = nil
                                    } label: {
                                        Text(AutoChessTeamTheme.name(for: tIdx))
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 7).frame(height: 28)
                                            .background(tOn ? tColor : tColor.opacity(0.18), in: Capsule())
                                            .overlay(Capsule().stroke(tColor.opacity(0.75), lineWidth: 1))
                                            .foregroundStyle(tOn ? .white : tColor)
                                    }.buttonStyle(.plain)
                                }
                            }

                            ForEach(players.sorted { game.seatNumber($0.id) < game.seatNumber($1.id) }, id: \.id) { u in
                                let on = draft.recipients.contains(u.id)
                                let hero = eng.state.heroes.first { $0.id == u.id }
                                let tColor = (isTeam && hero != nil) ? AutoChessTeamTheme.color(for: hero!.teamIndex) : GameTheme.primary
                                Button {
                                    prepare()
                                    game.grantRecipientsCustomized = true
                                    if on { draft.recipients.remove(u.id) } else { draft.recipients.insert(u.id) }
                                    game.autoChess.selectedMapHeroID = u.id
                                    if let hero {
                                        game.autoChess.selectedMapTeamIndex = isTeam ? hero.teamIndex : 0
                                        if let nid = eng.state.mapBoard?.teamProgress[hero.teamIndex]?.currentNodeID {
                                            let topo = AutoChessWorldTopology.build(config: eng.state.config, board: eng.state.mapBoard)
                                            let em = AutoChessVoxelElevationMap.cached(for: topo)
                                            if let nw = em.nodeByID[nid] {
                                                game.autoChess.focusMap(onWorldXY: nw.pos)
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 3) {
                                        Text("\(game.seatNumber(u.id))")
                                            .font(.system(size: 10, weight: .black, design: .rounded))
                                            .foregroundStyle(on ? tColor : .white)
                                            .frame(width: 16, height: 16)
                                            .background(on ? Color.white : tColor.opacity(0.85), in: Circle())
                                        Text(u.name.prefix(3))
                                            .font(.caption2.bold())
                                            .lineLimit(1)
                                    }
                                    .padding(.leading, 4).padding(.trailing, 7).frame(height: 28)
                                    .background(on ? tColor : Color.white.opacity(0.65), in: Capsule())
                                    .foregroundStyle(on ? .white : GameTheme.ink)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: 420)
                }

                HStack(spacing:4){
                    GrantDragHandle(systemImage:"star.fill",tint:Color(red:0.85,green:0.6,blue:0.12),amount:$draft.score){id in dropGrant(id,.score)}
                    ClassroomTextField(placeholder:"1",text:$draft.score,limit:3,keyboard:.numberPad).frame(width:36,height:36)
                }.padding(.horizontal,8).background(GlassFill.field,in:Capsule()).zIndex(1)
                Button{prepare();game.grantAutoChessScoreFromDraft()}label:{Label("G",systemImage:"star.fill")}
                    .buttonStyle(GlassIconButtonStyle(tint:Color(red:0.84,green:0.56,blue:0.10),prominent:true)).disabled(selected.isEmpty)
                    .teacherHoverHint("发放积分 (G)", "推动排名、英雄升星与孵化跟班蛋")

                HStack(spacing:4){
                    GrantDragHandle(systemImage:"bolt.fill",tint:.orange,amount:$draft.acEnergy){id in dropGrant(id,.acEnergy)}
                    ClassroomTextField(placeholder:"1",text:$draft.acEnergy,limit:2,keyboard:.numberPad).frame(width:30,height:36)
                }.padding(.horizontal,8).background(GlassFill.field,in:Capsule()).zIndex(1)
                Button{prepare();game.grantAutoChessEnergyFromDraft()}label:{Label("M",systemImage:"bolt.fill")}
                    .buttonStyle(GlassIconButtonStyle(tint:.orange)).disabled(selected.isEmpty)
                    .teacherHoverHint("发放破盾充能 (M)", "上限 3 格，每格提升 Boss 破盾爆发 +60%")
            } else {
                HStack(spacing:4){
                    GrantDragHandle(systemImage:"figure.walk",tint:GameTheme.primary,amount:$draft.steps){id in dropGrant(id,.steps)}
                    ClassroomTextField(placeholder:"0",text:$draft.steps,limit:3,keyboard:.numberPad).frame(width:40,height:36)
                }.padding(.horizontal,10).background(GlassFill.field,in:Capsule()).zIndex(1)
                HStack(spacing:4){
                    GrantDragHandle(systemImage:"bitcoinsign.circle.fill",tint:GameTheme.accent,amount:$draft.coins){id in dropGrant(id,.coins)}
                    ClassroomTextField(placeholder:"0",text:$draft.coins,limit:5,keyboard:.numberPad).frame(width:54,height:36)
                }.padding(.horizontal,10).background(GlassFill.field,in:Capsule()).zIndex(1)
                HStack(spacing:4){
                    GrantDragHandle(systemImage:"star.fill",tint:Color(red:0.85,green:0.6,blue:0.12),amount:$draft.score){id in dropGrant(id,.score)}
                    ClassroomTextField(placeholder:"0",text:$draft.score,limit:4,keyboard:.numberPad).frame(width:44,height:36)
                }.padding(.horizontal,10).background(GlassFill.field,in:Capsule()).zIndex(1)
                Button{prepare();game.grantFromDraft()}label:{Label("发放 G",systemImage:"gift.fill")}
                    .buttonStyle(GlassIconButtonStyle(tint:GameTheme.accent,prominent:true)).disabled(selected.isEmpty || game.busy)
            }
            Button{
                prepare()
                if isAC {
                    game.autoChess.undoLastAction()
                    game.message = game.autoChess.statusMessage
                    game.revision += 1
                } else {
                    game.undoTeacherAction()
                }
            }label:{Label("撤销",systemImage:"arrow.uturn.backward")}
                .disabled(isAC ? !game.autoChess.canUndo : (!game.backend.canUndoTeacherAction || game.busy))
                .teacherHoverHint("撤销上一步", "撤回最近一次加分、充能或掷骰操作")
            Spacer(minLength:0)
        }.buttonStyle(GlassIconButtonStyle()).padding(.horizontal,10).padding(.vertical,6).glassPanel(radius:20,padding:0)
            .disabled(players.isEmpty || (!isAC && game.campaign?.isCompleted==true))
            .onAppear{
                if draft.recipients.isEmpty,!game.grantRecipientsCustomized {
                    if isAC,let id=game.activeGrantPlayerIDs.first {draft.recipients=[id]}
                    else if let id=game.campaign?.selectedPlayerID {draft.recipients=[id]}
                }
            }
    }
    /// Tick any number of players; whole groups in one tap. Stays open until tapped outside or 完成.
    private var recipientPicker:some View {
        VStack(alignment:.leading,spacing:12){
            HStack{
                VStack(alignment:.leading,spacing:2){
                    Label("发放对象 · 已选 \(selected.count)",systemImage:"person.2.fill").font(.headline)
                    Text(isAC ? "按 1–7 勾选 · 长按改座号 · ⭐积分=排名+升星+孵蛋(G) · ⚡充能=破盾爆发+60%/格(M)" : "点选或绘本页按1–7勾选 · 长按改编号 · G发金币 M发体力（连按两下按输入框）").font(.caption).foregroundStyle(GameTheme.muted)
                }
                Spacer()
                Button("完成"){picking=false}.bold()
            }
            HStack(spacing:8){
                chip("全员",systemImage:"person.3.fill",on:selected.count==players.count && !players.isEmpty){game.grantRecipientsCustomized=true;draft.recipients=Set(players.map(\.id))}
                chip("清空",systemImage:"xmark.circle",on:false){game.grantRecipientsCustomized=true;draft.recipients=[]}
                ForEach(teams){team in
                    let members=Set(players.filter{$0.teamID==team.id}.map(\.id))
                    chip(team.name,systemImage:"flag.fill",on:!members.isEmpty && members.isSubset(of:draft.recipients)){
                        game.grantRecipientsCustomized=true
                        // Tap a group: tick all of it; tap again (all ticked): untick it.
                        if members.isSubset(of:draft.recipients){draft.recipients.subtract(members)}else{draft.recipients.formUnion(members)}
                    }
                }
            }
            LazyVGrid(columns:[GridItem(.adaptive(minimum:150),spacing:8)],spacing:8){
                ForEach(players.sorted{game.seatNumber($0.id)<game.seatNumber($1.id)}){unit in
                    let on=draft.recipients.contains(unit.id)
                    Button{game.grantRecipientsCustomized=true;if on{draft.recipients.remove(unit.id)}else{draft.recipients.insert(unit.id)}}label:{
                        HStack(spacing:8){
                            Image(systemName:on ? "checkmark.circle.fill":"circle").foregroundStyle(on ? GameTheme.primary:GameTheme.muted)
                            // The number key that ticks this player (long-press to change it).
                            Text("\(game.seatNumber(unit.id))").font(.system(size:13,weight:.heavy,design:.rounded)).foregroundStyle(.white)
                                .frame(width:22,height:22).background(GameTheme.primary.opacity(0.85),in:Circle())
                            Text(unit.name).lineLimit(1).minimumScaleFactor(0.7)
                            Spacer(minLength:0)
                        }.padding(.horizontal,12).frame(height:44)
                        .background(on ? GameTheme.primary.opacity(0.14):Color.white.opacity(0.55),in:RoundedRectangle(cornerRadius:12,style:.continuous))
                    }.buttonStyle(.plain)
                    .contextMenu{
                        Section("长按改编号（数字键按编号勾选）"){
                            ForEach(1...max(1,players.count),id:\.self){n in
                                Button{game.setSeatNumber(unit.id,n)}label:{
                                    let holder=game.player(forSeat:n).map{game.activeGrantDisplayName(for:$0)}
                                    Label("编号 \(n)"+(holder.map{" · 现为"+$0} ?? ""),systemImage:game.seatNumber(unit.id)==n ? "checkmark":"number")
                                }
                            }
                        }
                    }
                }
            }
        }.padding(16).frame(width:520).foregroundStyle(GameTheme.ink)
    }
    private func chip(_ title:String,systemImage:String,on:Bool,action:@escaping ()->Void)->some View {
        Button(action:action){Label(title,systemImage:systemImage).font(.subheadline.bold()).padding(.horizontal,12).frame(height:36)
            .background(on ? GameTheme.primary:Color.white.opacity(0.6),in:Capsule()).foregroundStyle(on ? Color.white:GameTheme.ink)}.buttonStyle(.plain)
    }
}

/// Where the players' cards sit (picture book cards or game HUD/turn-order targets), so a grant icon
/// dragged from the bar knows which player it was let go over.
@MainActor final class BookDropTargets:ObservableObject {
    enum Source:Hashable {case book,game}
    static let shared=BookDropTargets()
    var activeSource:Source = .book
    private var bySource:[Source:[String:CGRect]]=[:]
    func setFrame(_ frame:CGRect?,for id:String,source:Source) {
        if let frame {bySource[source,default:[:]][id]=frame}
        else {bySource[source]?[id]=nil}
    }
    func setAllFrames(_ frames:[String:CGRect],source:Source) {
        bySource[source]=frames
    }
    /// The card under the dragged icon (highlighted).
    @Published var hover:String?
    func target(at point:CGPoint)->String? {bySource[activeSource]?.first{$0.value.contains(point)}?.key}
    /// The box whose icon is being dragged: digits typed meanwhile set its amount (the first digit replaces it).
    var dragging:Binding<String>?
    @Published var isDragging=false
    private var typedDuringDrag=false
    func beginDrag(_ amount:Binding<String>) {dragging=amount;typedDuringDrag=false;isDragging=true}
    func endDrag() {dragging=nil;isDragging=false}
    /// Digits / Backspace while a grant icon is held; true when the key was used.
    func dragKey(_ key:UIKey)->Bool {
        guard let box=dragging else{return false}
        if key.keyCode == .keyboardDeleteOrBackspace {box.wrappedValue=String(box.wrappedValue.dropLast());typedDuringDrag=true;return true}
        let c=key.charactersIgnoringModifiers
        guard c.count==1,let d=c.first,d.isASCII,d.isNumber else{return false}
        let next=(typedDuringDrag ? box.wrappedValue:"")+String(d)
        box.wrappedValue=String(next.prefix(5));typedDuringDrag=true;return true
    }
}

/// The step / coin icon of a grant box. Drag it onto a player's card: that player gets the box's amount.
struct GrantDragHandle:View {
    let systemImage:String
    let tint:Color
    @Binding var amount:String
    let onDrop:(String)->Void
    @ObservedObject private var targets=BookDropTargets.shared
    @State private var drag:CGSize?
    var body:some View {
        Image(systemName:systemImage).foregroundStyle(tint)
            .frame(width:22,height:36).contentShape(Rectangle())
            .overlay{
                if let drag {
                    // The amount follows the pointer so it is clear what lands on the card.
                    Label(String(BookGrantDraft.amount(amount)),systemImage:systemImage)
                        .font(.system(size:20,weight:.heavy,design:.rounded)).monospacedDigit()
                        .padding(.horizontal,14).frame(height:40)
                        .background(tint,in:Capsule()).foregroundStyle(.white)
                        .shadow(color:.black.opacity(0.3),radius:6,y:3)
                        .fixedSize().offset(drag).allowsHitTesting(false)
                }
            }
            .gesture(DragGesture(minimumDistance:3,coordinateSpace:.global)
                .onChanged{g in
                    if drag == nil {
                        // Hand the keyboard back to the window so digits typed while holding reach the box.
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
                        targets.beginDrag($amount)
                    }
                    drag=g.translation
                    let id=targets.target(at:g.location)
                    if id != targets.hover {targets.hover=id}
                }
                .onEnded{g in
                    targets.endDrag()
                    if let id=targets.target(at:g.location) {onDrop(id)}
                    drag=nil;targets.hover=nil
                })
            .help("拖到玩家卡片上发放；拖着时可直接敲数字改数量")
            .accessibilityHint("拖到玩家卡片上发放")
    }
}
