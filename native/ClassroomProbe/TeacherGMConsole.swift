import SwiftUI
import ClassroomGameCore
import MeadowWorldSupport

struct TeacherGMConsole:View {
    @ObservedObject var game:MeadowTeacherCoordinator
    var onClose:()->Void
    @State private var selected="p1"
    @State private var name=""
    @State private var values:[String:String]=[:]
    @State private var inventory:[String:String]=[:]
    @State private var skillUses:[String:String]=[:]
    @State private var buffEnabled=false
    @State private var buffAmount="0"
    @State private var buffRounds="1"
    @State private var draft:TeacherPlayerEdit?
    @State private var search=""
    @State private var bagFilter=BagFilter.owned
    @State private var notice="改动仅在点击保存后生效。"
    private var players:[GameUnit] {game.campaign?.engine.state.players ?? []}
    private var current:GameUnit? {game.campaign?.engine.state.units[selected]}
    private var catalog:GameCatalog? {game.campaign?.engine.catalog}
    private let resourceFields=[("health","当前生命"),("shield","当前护盾"),("ap","当前行动点"),("coins","金币"),("score","个人积分")]
    private let attributeFields=[("maximumHealth","基础最大生命"),("baseAP","基础行动点"),("maximumAP","基础行动点上限"),("damage","基础伤害加成"),("range","基础射程加成")]
    var body:some View {
        NavigationStack {
            Form {
                Section("编辑对象 · 仅教师可见") {
                    Picker("玩家",selection:$selected){ForEach(players){Text($0.name+($0.host ? " · 老师":"")).tag($0.id)}}
                    ClassroomTextField(placeholder:"姓名",text:$name)
                    Text(notice).font(.callout).foregroundStyle(.secondary)
                }.glassRow()
                Section {
                    NavigationLink { TeacherDropConsole(game:game) } label: {
                        Label(game.campaign?.engine.state.battle != nil ? "调整当前战斗怪物的掉落":"调整怪物掉落",systemImage:"shippingbox.fill")
                    }
                }.glassRow()
                resources
                attributes
                buffsAndSkills
                backpack
            }.glassSheet().navigationTitle("GM · 玩家数值与背包")
                .toolbar {
                    ToolbarItem(placement:.cancellationAction){Button("关闭"){onClose()}}
                    ToolbarItem(placement:.bottomBar){Button("撤销最近一次GM/发放"){if game.undoTeacherAction(){reload();notice=game.message}else{notice=game.message}}.disabled(game.busy || !game.backend.canUndoTeacherAction)}
                    ToolbarItem(placement:.confirmationAction){Button("保存修改"){save()}.disabled(game.busy || current==nil || game.campaign?.isCompleted==true)}
                }
                .onAppear{selected=game.campaign?.selectedPlayerID ?? players.first?.id ?? "p1";reload()}
                .onChange(of:selected){_,_ in reload()}
        }
    }
    private var resources:some View {
        Section("当前资源 · 绝对设置") {
            ForEach(resourceFields,id:\.0){field in numeric(field.1,key:field.0)}
            Text("生命不能超过含装备加成的最大生命，行动点不能超过个人上限。设为倒地会清除护盾和增伤；复活沿用下一轮可行动规则。").font(.caption)
            if let c=game.campaign,c.travel?.actors.contains(selected)==true{Text("该成员仍在道路上；设为倒地需先抵达建筑节点。").font(.caption)}
        }.glassRow()
    }
    private var attributes:some View {
        Section("基础属性 · 装备加成另计") {
            ForEach(attributeFields,id:\.0){field in numeric(field.1,key:field.0)}
            if let unit=current,let catalog,let result=try? GameRules.attributes(unit,catalog:catalog){
                Text("当前最终值：生命上限 \(result.maximumHealth) · 伤害加成 \(result.damage) · 基础行动 \(result.baseAP) · 行动上限 \(result.maximumAP) · 射程加成 \(result.range)").font(.caption)
            }
            Text("提高上限不会自动回满生命、行动点或地图移动条。降低上限时，请同时将当前资源改到合法范围。").font(.caption)
        }.glassRow()
    }
    private var buffsAndSkills:some View {
        Section("临时增伤与技能次数") {
            Toggle("启用临时增伤",isOn:$buffEnabled)
            if buffEnabled {
                HStack{Text("增伤数值");ClassroomTextField(placeholder:"0",text:$buffAmount,limit:12,keyboard:.numbersAndPunctuation,alignment:.right)}
                HStack{Text("剩余轮数");ClassroomTextField(placeholder:"1",text:$buffRounds,limit:12,keyboard:.numberPad,alignment:.right)}
            }
            ForEach(skillUses.keys.sorted(),id:\.self){id in
                HStack {
                    Text((try? catalog?.skill(id).name) ?? id)
                    Spacer()
                    Text("已用")
                    ClassroomTextField(placeholder:"0",text:Binding(get:{skillUses[id] ?? "0"},set:{skillUses[id]=$0}),limit:12,keyboard:.numberPad,alignment:.right).frame(width:70)
                    if let c=catalog,let definition=try? c.skill(id),let limit=definition.uses{Text("/\(limit)").foregroundStyle(.secondary)}
                }
            }
            Button("将这些技能的已用次数设为0"){for id in skillUses.keys{skillUses[id]="0"}}
        }.glassRow()
    }
    private enum BagFilter:String,CaseIterable {case owned="已有",all="全部",weapon="武器",armor="护甲",accessory="饰品",supply="补给"}
    private func matches(_ item:ItemDefinition)->Bool {
        switch bagFilter {
        case .owned:return (Int(inventory[item.id] ?? "0") ?? 0)>0
        case .all:return true
        case .weapon:return item.slot == .weapon
        case .armor:return item.slot == .armor
        case .accessory:return item.slot == .accessory
        case .supply:return item.slot == nil
        }
    }
    private var backpack:some View {
        Section("个人背包 · 点 − / ＋ 立即生效（每次可撤销）") {
            Picker("分类",selection:$bagFilter){ForEach(BagFilter.allCases,id:\.self){Text($0.rawValue).tag($0)}}.pickerStyle(.segmented)
            ClassroomTextField(placeholder:"按物品名称搜索",text:$search)
            let items=(catalog?.items ?? []).filter{(search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) && matches($0)}
            if items.isEmpty {Text(bagFilter == .owned ? "背包是空的，切到“全部”添加物品。":"没有符合的物品。").font(.callout).foregroundStyle(.secondary)}
            ForEach(items){item in
                let count=Int(inventory[item.id] ?? "0") ?? 0
                let rarity=MeadowItemRarity.of(item.id,item:item)
                HStack(spacing:10) {
                    Image(uiImage:MeadowItemIcon.image(item.id,item:item,side:36)).interpolation(.none).resizable().frame(width:36,height:36)
                    VStack(alignment:.leading,spacing:1) {
                        Text(item.name).font(.body.weight(.semibold))
                        Text(rarity.title+(item.slot.map{" · "+["weapon":"武器","armor":"护甲","accessory":"饰品"][$0.rawValue]!} ?? " · 补给")+(current?.equipment.itemIDs.contains(item.id)==true ? " · 穿着中":"")).font(.caption).foregroundStyle(Color(rarity.color))
                    }
                    Spacer()
                    quickButton("minus",enabled:count>0){quickAdjust(item.id,-1)}
                    Text("\(count)").font(.title3.monospacedDigit().weight(.bold)).frame(minWidth:34)
                    quickButton("plus",enabled:true){quickAdjust(item.id,1)}
                    Menu {
                        ForEach([5,10],id:\.self){n in Button("＋\(n)"){quickAdjust(item.id,n)}}
                        Button("清零",role:.destructive){quickAdjust(item.id,-count)}.disabled(count==0)
                    } label: {Image(systemName:"ellipsis.circle").font(.title3)}.menuStyle(.borderlessButton).frame(width:32)
                }
            }
            Text("只调整个人背包：已穿戴的装备、队伍仓库保持原样。最上方“撤销最近一次GM/发放”可撤回。").font(.caption)
        }.glassRow()
    }
    private func quickButton(_ symbol:String,enabled:Bool,action:@escaping ()->Void)->some View {
        Button(action:action){Image(systemName:symbol).font(.body.weight(.bold)).frame(width:34,height:30)}
            .buttonStyle(.bordered).disabled(!enabled || game.busy || game.campaign?.isCompleted==true)
    }
    /// One tap changes this item's count right away (its own GM step), leaving the other fields' unsaved edits as they are.
    private func quickAdjust(_ item:String,_ delta:Int) {
        guard let unit=current,delta != 0 else{return}
        var value=TeacherPlayerEdit(unit:unit),bag=unit.inventory
        let n=max(0,min(999,(bag[item] ?? 0)+delta))
        if n==0 {bag.removeValue(forKey:item)} else {bag[item]=n}
        value.inventory=bag
        if game.saveGM(selected,value:value) {
            inventory[item]=String(n);draft?.inventory=bag
            notice="已改：\((try? catalog?.item(item).name) ?? item) × \(n)"
        } else {notice=game.message}
    }
    private func numeric(_ title:String,key:String)->some View {
        HStack{Text(title);Spacer();ClassroomTextField(placeholder:"0",text:Binding(get:{values[key] ?? "0"},set:{values[key]=$0}),limit:12,keyboard:.numbersAndPunctuation,alignment:.right).frame(width:140)}
    }
    private func reload(){
        guard let unit=current else{return}
        draft=TeacherPlayerEdit(unit:unit);name=unit.name
        values=["health":String(unit.health),"shield":String(unit.shield),"ap":String(unit.ap),"coins":String(unit.coins),"score":String(unit.score),"maximumHealth":String(unit.baseAttributes.maximumHealth),"baseAP":String(unit.baseAttributes.baseAP),"maximumAP":String(unit.baseAttributes.maximumAP),"damage":String(unit.baseAttributes.damage),"range":String(unit.baseAttributes.range)]
        inventory=unit.inventory.mapValues{String($0)}
        let learned=catalog.flatMap{try? GameRules.skills(unit,catalog:$0)} ?? []
        let ids=Set(learned+Array(unit.skillUses.keys))
        skillUses=Dictionary(uniqueKeysWithValues:ids.map{($0,String(unit.skillUses[$0] ?? 0))})
        buffEnabled=unit.damageBuff != nil;buffAmount=String(unit.damageBuff?.amount ?? 0);buffRounds=String(unit.damageBuff?.roundsLeft ?? 1)
        search="";notice="改动仅在点击保存后生效。"
    }
    private func save(){
        guard var value=draft else{return}
        let numbers=values.compactMapValues{Int($0)},bag=inventory.compactMapValues{Int($0)},uses=skillUses.compactMapValues{Int($0)}
        guard numbers.count==values.count,bag.count==inventory.count,uses.count==skillUses.count else{notice="请输入可保存的整数，空白或超范围数字不会保存。";return}
        value.name=name;value.attributes=Attributes(maximumHealth:numbers["maximumHealth"]!,damage:numbers["damage"]!,baseAP:numbers["baseAP"]!,maximumAP:numbers["maximumAP"]!,range:numbers["range"]!)
        value.health=numbers["health"]!;value.shield=numbers["shield"]!;value.ap=numbers["ap"]!;value.coins=numbers["coins"]!;value.score=numbers["score"]!
        value.inventory=bag;value.skillUses=uses
        if buffEnabled {
            guard let amount=Int(buffAmount),let rounds=Int(buffRounds) else{notice="请输入有效的增伤数值与轮数。";return}
            value.damageBuff=DamageBuff(amount:amount,roundsLeft:rounds,appliedRound:value.damageBuff?.appliedRound ?? game.campaign?.engine.state.battle?.round ?? 0)
        }else{value.damageBuff=nil}
        if game.saveGM(selected,value:value){reload();notice="已保存，可继续调整或关闭窗口。"}else{notice=game.message}
    }
}

// MARK: - Auto-Chess GM Console (Unified Resource & Army Manager)

struct AutoChessGMConsole: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var autoChess: AutoChessCoordinator
    var onClose: () -> Void

    enum Tab: Int, CaseIterable {
        case hero = 0
        case teamAndMatch = 1
    }

    @State private var tab: Tab = .hero
    @State private var selectedHeroID: String = ""
    @State private var nameText: String = ""
    @State private var selectedClassID: String = "adventurer"
    @State private var selectedTeamIndex: Int = 0
    @State private var scoreText: String = "0"
    @State private var starValue: Int = 1
    @State private var xpText: String = "0"
    @State private var resonanceValue: Int = 0
    @State private var batteriesValue: Int = 0
    @State private var rageMarkValue: Bool = false
    @State private var personalGoalValue: Bool = false
    @State private var addMinionSpecies: String = "slime"
    @State private var addMinionStar: Int = 1
    @State private var notice: String = "⭐ 积分驱动排名/升星/孵蛋；⚡ 破盾充能专为 Boss 破盾爆发。所有修改均可撤销。"

    private var eng: AutoChessEngine? { autoChess.engine }
    private var catalog: GameCatalog { autoChess.catalog }
    private var heroes: [AutoChessHero] {
        (eng?.state.heroes ?? []).sorted { a, b in
            let sa = game.seatNumber(a.id), sb = game.seatNumber(b.id)
            return sa == sb ? a.id < b.id : sa < sb
        }
    }
    private var currentHero: AutoChessHero? {
        eng?.state.heroes.first(where: { $0.id == selectedHeroID }) ?? heroes.first
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("👤 学生资源与军团").tag(Tab.hero)
                    Text("🚩 队伍祝福与战局").tag(Tab.teamAndMatch)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 6)

                Form {
                    resourceGuideSection
                    if tab == .hero {
                        heroPickerAndProfileSection
                        heroCoreResourcesSection
                        heroMinionsSection
                        heroEquipmentSection
                    } else {
                        teamsSection
                        matchConfigSection
                    }
                }
                .glassSheet()
            }
            .navigationTitle("GM · 自走棋数值与军团")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { onClose() }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        autoChess.undoLastAction()
                        reloadSelectedHero()
                        notice = autoChess.statusMessage
                        game.revision += 1
                    } label: {
                        Label("撤销最近一次 GM / 发放", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(!autoChess.canUndo)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if tab == .hero {
                        Button("保存基础与资源") { saveHeroCoreEdits() }
                            .disabled(currentHero == nil)
                    }
                }
            }
            .onAppear {
                if selectedHeroID.isEmpty {
                    selectedHeroID = heroes.first?.id ?? ""
                }
                reloadSelectedHero()
            }
            .onChange(of: selectedHeroID) { _, _ in
                reloadSelectedHero()
            }
        }
    }

    // MARK: - 1. Clear Resource Taxonomy Legend

    private var resourceGuideSection: some View {
        Section("自走棋资源体系说明（无金币）") {
            VStack(alignment: .leading, spacing: 5) {
                Label("⭐ 积分（唯一主货币）：同时计入排名 + 涨英雄星级经验 + 每达间隔自动孵跟班蛋", systemImage: "star.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(red: 0.65, green: 0.44, blue: 0.06))
                Label("⚡ 破盾充能（0–3 格）：Boss 锁盾答对时引爆，每格使破盾爆发伤害 +60%（满格 +180%）", systemImage: "bolt.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                Label("🐾 跟班 / ⚔️ 装备锻造 / ✨ 羁绊祝福：以下均支持点按即时修改，并纳入 20 步撤销", systemImage: "sparkles")
                    .font(.caption)
                    .foregroundStyle(GameTheme.muted)
                Text(notice)
                    .font(.caption.bold())
                    .foregroundStyle(GameTheme.primary)
                    .padding(.top, 2)
            }
        }.glassRow()
    }

    // MARK: - 2. Hero Picker & Profile

    private var heroPickerAndProfileSection: some View {
        Section("编辑学生 · 仅教师可见") {
            Picker("选择学生", selection: $selectedHeroID) {
                ForEach(heroes) { h in
                    let seat = game.seatNumber(h.id)
                    let teamTag = (eng?.state.config.mode.isTeamMode == true) ? " · \(AutoChessTeamTheme.name(for: h.teamIndex))" : ""
                    Text("[\(seat)号] \(h.name)\(teamTag) · \(h.personalScore)分 · \(h.star)★").tag(h.id)
                }
            }

            if let eng, let hero = currentHero {
                let stats = eng.heroCombatStats(for: hero, catalog: catalog)
                let faction = AutoChessEngine.faction(forClass: hero.classID)
                HStack(spacing: 12) {
                    Text("\(faction.icon)\(faction.title) · \(stats.row.title)\(stats.isMelee ? "近战" : "远程")")
                        .font(.caption.bold())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(GameTheme.primary.opacity(0.14), in: Capsule())
                    Text("面板：HP \(stats.maxHP) · 攻 \(stats.attack) · 破盾 \(stats.shieldBreakPower) · 开局盾 \(stats.startShield)")
                        .font(.caption)
                        .foregroundStyle(GameTheme.muted)
                        .monospacedDigit()
                }

                HStack {
                    Text("学生姓名")
                    Spacer()
                    ClassroomTextField(placeholder: "姓名", text: $nameText, limit: 24, alignment: .right)
                        .frame(width: 200)
                }

                Picker("英雄职业", selection: $selectedClassID) {
                    ForEach(catalog.classes, id: \.id) { cls in
                        let f = AutoChessEngine.faction(forClass: cls.id)
                        let row = AutoChessEngine.formationRow(forClass: cls.id)
                        let melee = AutoChessEngine.isMelee(classID: cls.id) ? "近战" : "远程"
                        Text("\(f.icon) \(cls.name)（\(f.title)·\(row.title)\(melee)）").tag(cls.id)
                    }
                }

                if eng.state.config.mode.isTeamMode {
                    Picker("所属队伍", selection: $selectedTeamIndex) {
                        ForEach(0..<eng.state.config.mode.teamCount, id: \.self) { tIdx in
                            Text("\(AutoChessTeamTheme.badge(for: tIdx)) \(AutoChessTeamTheme.name(for: tIdx))").tag(tIdx)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }.glassRow()
    }

    // MARK: - 3. Core Resources

    private var heroCoreResourcesSection: some View {
        Section("核心资源与成长（点右上角「保存基础与资源」生效，快捷按钮即时生效）") {
            if let eng, let hero = currentHero {
                HStack(spacing: 8) {
                    Label("⭐ 个人积分", systemImage: "star.fill")
                        .foregroundStyle(Color(red: 0.72, green: 0.48, blue: 0.06))
                    Spacer()
                    ClassroomTextField(placeholder: "0", text: $scoreText, limit: 6, keyboard: .numberPad, alignment: .right)
                        .frame(width: 90)
                    ForEach([-5, -1, 1, 5], id: \.self) { delta in
                        Button(delta > 0 ? "+\(delta)" : "\(delta)") {
                            let base = Int(scoreText) ?? hero.personalScore
                            let next = max(0, base + delta)
                            scoreText = String(next)
                            if let err = autoChess.applyGM("\(hero.name) 积分 → \(next)") { e in
                                e.gmSetHeroResources(studentID: hero.id, personalScore: next)
                            } {
                                notice = err
                            } else {
                                reloadSelectedHero()
                                notice = "已设 \(hero.name) 积分为 \(next)（队伍分同步更新）"
                                game.revision += 1
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }

                HStack {
                    Label("✨ 英雄星级", systemImage: "sparkles")
                    Spacer()
                    Picker("", selection: $starValue) {
                        ForEach(1...5, id: \.self) { s in
                            Text("\(s)★").tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                    .onChange(of: starValue) { _, nextStar in
                        let thresholds = eng.starThresholds
                        let floorXP = thresholds[min(4, max(0, nextStar - 1))]
                        if (Int(xpText) ?? 0) < floorXP || nextStar < 5 {
                            xpText = String(floorXP)
                        }
                        if nextStar < 5 { resonanceValue = 0 }
                    }
                }

                HStack {
                    Text("成长经验 XP（阈值：\(eng.starThresholds.dropFirst().enumerated().map { "\($0.offset + 2)★:\($0.element)" }.joined(separator: " / "))）")
                        .font(.caption)
                        .foregroundStyle(GameTheme.muted)
                    Spacer()
                    ClassroomTextField(placeholder: "0", text: $xpText, limit: 6, keyboard: .numberPad, alignment: .right)
                        .frame(width: 90)
                }

                if starValue >= 5 {
                    Stepper("🌌 神化共鸣：+\(resonanceValue)（全属性 +\(resonanceValue * 8)%）", value: $resonanceValue, in: 0...99)
                }

                HStack {
                    Label("⚡ 破盾充能", systemImage: "bolt.fill")
                        .foregroundStyle(.orange)
                    Spacer()
                    Picker("", selection: $batteriesValue) {
                        Text("0格 (+0%)").tag(0)
                        Text("1格 (+60%)").tag(1)
                        Text("2格 (+120%)").tag(2)
                        Text("3格 (+180%)").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 340)
                }

                HStack {
                    Text("当前孵蛋进度：\(Int(hero.eggProgress.rounded(.down))) / \(eng.eggInterval) 次")
                        .font(.caption)
                        .foregroundStyle(GameTheme.muted)
                    Spacer()
                    Button("🎲 立即按正常答对 +1（联动升星+孵蛋）") {
                        autoChess.praise(studentID: hero.id)
                        reloadSelectedHero()
                        notice = autoChess.statusMessage
                        game.revision += 1
                    }
                    .buttonStyle(.bordered)
                }

                Toggle("🔥 蓄怒印记（下次破盾答对触发雪耻 ×200% 爆发）", isOn: $rageMarkValue)
                if !eng.state.config.mode.isTeamMode {
                    Toggle("👑 个人达标金冠（全军攻速 +15%）", isOn: $personalGoalValue)
                }
            }
        }.glassRow()
    }

    // MARK: - 4. Minion Army Manager

    private var heroMinionsSection: some View {
        Section("🐾 跟班军团（最多 3 槽 · 点按即时生效）") {
            if let eng, let hero = currentHero {
                if hero.minions.isEmpty {
                    Text("该学生目前没有跟班，可在下方一键空降或指定添加。")
                        .font(.callout)
                        .foregroundStyle(GameTheme.muted)
                } else {
                    ForEach(hero.minions) { m in
                        let mStats = eng.minionCombatStats(for: m, catalog: catalog)
                        let mName = (try? catalog.monster(m.species).name) ?? m.species
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(m.faction.icon) \(mName) · \(m.star)★\(m.enhanceLevel > 0 ? " +\(m.enhanceLevel)阶" : "")")
                                    .font(.body.weight(.semibold))
                                Text("\(m.faction.title) · \(mStats.row.title)\(mStats.isMelee ? "近战" : "远程") · HP \(mStats.maxHP) · 攻 \(mStats.attack)")
                                    .font(.caption)
                                    .foregroundStyle(GameTheme.muted)
                                    .monospacedDigit()
                            }
                            Spacer()
                            Button("-★") { adjustMinion(hero: hero, minion: m, star: max(1, m.star - 1)) }
                                .buttonStyle(.bordered).disabled(m.star <= 1)
                            Button("+★") { adjustMinion(hero: hero, minion: m, star: min(3, m.star + 1)) }
                                .buttonStyle(.bordered).disabled(m.star >= 3)
                            Button("+阶") { adjustMinion(hero: hero, minion: m, enhance: m.enhanceLevel + 1) }
                                .buttonStyle(.bordered)
                            Button(role: .destructive) { adjustMinion(hero: hero, minion: m, remove: true) } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }

                HStack(spacing: 8) {
                    Picker("物种", selection: $addMinionSpecies) {
                        ForEach(AutoChessFaction.allCases, id: \.self) { faction in
                            ForEach(faction.allMinionSpecies, id: \.self) { sp in
                                let label = (try? catalog.monster(sp).name) ?? sp
                                let tier = AutoChessEngine.minionTier(for: sp)
                                Text("\(faction.icon) \(label)（T\(tier)·\(AutoChessEngine.formationRow(forMinion: sp).title)）").tag(sp)
                            }
                        }
                    }
                    .frame(maxWidth: 280)
                    Picker("星级", selection: $addMinionStar) {
                        Text("1★").tag(1)
                        Text("2★").tag(2)
                        Text("3★").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                    Button("添加跟班") {
                        let mName = (try? catalog.monster(addMinionSpecies).name) ?? addMinionSpecies
                        if let err = autoChess.applyGM("给 \(hero.name) 添加 \(addMinionStar)★ \(mName)") { e in
                            _ = e.gmAddMinion(studentID: hero.id, species: addMinionSpecies, star: addMinionStar)
                        } {
                            notice = err
                        } else {
                            reloadSelectedHero()
                            notice = "已为 \(hero.name) 添加 \(addMinionStar)★ \(mName)（满足条件将自动三合一或替换）"
                            game.revision += 1
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    Spacer(minLength: 0)
                    Button("🎲 智能引力空降") {
                        if let err = autoChess.applyGM("给 \(hero.name) 智能引力空降 1 只跟班") { e in
                            let sp = e.draftMinionSpecies(for: hero.id)
                            _ = e.gmAddMinion(studentID: hero.id, species: sp, star: 1)
                        } {
                            notice = err
                        } else {
                            reloadSelectedHero()
                            notice = "已按智能引力为 \(hero.name) 空降跟班"
                            game.revision += 1
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }.glassRow()
    }

    // MARK: - 5. Equipment & Forging

    private var heroEquipmentSection: some View {
        Section("⚔️ 装备与锻造（武器 / 防具 / 饰品 · 点按即时生效）") {
            if let hero = currentHero {
                let activeSets = AutoChessEngine.activeSets(for: hero, catalog: catalog)
                if !activeSets.isEmpty {
                    Text("已激活套装：" + activeSets.map { "「\($0.set.name)」(\($0.count)件)" }.joined(separator: " · "))
                        .font(.caption.bold())
                        .foregroundStyle(.purple)
                }
                ForEach([ItemSlot.weapon, .armor, .accessory], id: \.self) { slot in
                    let slotLabel = slot == .weapon ? "武器" : (slot == .armor ? "防具" : "饰品")
                    let itemID = hero.equipped[slot]
                    let itemDef = itemID.flatMap { try? catalog.item($0) }
                    let forge = hero.forgeLevels[slot, default: 0]
                    let candidates = catalog.items
                        .filter { $0.kind == .equipment && $0.slot == slot }
                        .sorted {
                            let r0 = AutoChessEngine.equipmentTierRank($0.id, catalog: catalog)
                            let r1 = AutoChessEngine.equipmentTierRank($1.id, catalog: catalog)
                            return r0 == r1 ? $0.name < $1.name : r0 > r1
                        }
                    HStack(spacing: 10) {
                        if let itemID, let itemDef {
                            Image(uiImage: MeadowItemIcon.image(itemID, item: itemDef, side: 32))
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 32, height: 32)
                        } else {
                            Image(systemName: slot == .weapon ? "flame.fill" : (slot == .armor ? "shield.fill" : "sparkles"))
                                .frame(width: 32, height: 32)
                                .foregroundStyle(GameTheme.muted)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(slotLabel)：\(itemDef?.name ?? "未穿戴")")
                                .font(.body.weight(.semibold))
                            Text("锻造强化：+\(forge)（\(slot == .weapon ? "攻击 +\(forge * 2)" : (slot == .armor ? "生命 +\(forge * 4)" : "破盾 +\(forge)"))）")
                                .font(.caption)
                                .foregroundStyle(GameTheme.muted)
                        }
                        Spacer()
                        Button("−") { setEquipment(hero: hero, slot: slot, itemID: itemID, forge: max(0, forge - 1)) }
                            .buttonStyle(.bordered).disabled(forge <= 0)
                        Button("+锻造") { setEquipment(hero: hero, slot: slot, itemID: itemID, forge: forge + 1) }
                            .buttonStyle(.bordered)
                        Menu("换装") {
                            Button("卸下当前装备", role: .destructive) {
                                setEquipment(hero: hero, slot: slot, itemID: nil, forge: forge)
                            }
                            .disabled(itemID == nil)
                            Divider()
                            ForEach(candidates) { cand in
                                let rank = AutoChessEngine.equipmentTierRank(cand.id, catalog: catalog)
                                let tierTag = ["", "普通", "稀有", "史诗", "传说", "星穹"][min(5, max(0, rank))]
                                Button {
                                    setEquipment(hero: hero, slot: slot, itemID: cand.id, forge: forge)
                                } label: {
                                    Label("[\(tierTag)] \(cand.name)", systemImage: cand.id == itemID ? "checkmark" : "shield")
                                }
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }.glassRow()
    }

    // MARK: - 6. Teams & Blessings

    private var teamsSection: some View {
        Group {
            if let eng {
                ForEach(eng.activeTeamIndices, id: \.self) { tIdx in
                    let tName = eng.state.config.mode.isTeamMode ? "\(AutoChessTeamTheme.badge(for: tIdx)) \(AutoChessTeamTheme.name(for: tIdx))" : "全班联军"
                    let bonus = eng.state.teamBonusScores[tIdx, default: 0]
                    let charges = eng.state.teamSynergyCharges[tIdx, default: 0]
                    let activeSyn = eng.activeSynergies(forTeam: tIdx).filter { $0.tier > .none }
                    let currentBlessings = Set(eng.state.teamBlessings[tIdx, default: []])

                    Section("\(tName) · 当前总分 \(eng.teamScore(for: tIdx))") {
                        if activeSyn.isEmpty {
                            Text("当前羁绊：暂未激活（同阵营满 2 人点亮铜阶）")
                                .font(.caption)
                                .foregroundStyle(GameTheme.muted)
                        } else {
                            Text("已激活羁绊：" + activeSyn.map { "\($0.faction.icon)\($0.faction.title)\($0.tier.title)(\($0.totalCount))" }.joined(separator: " · "))
                                .font(.caption.bold())
                                .foregroundStyle(GameTheme.primary)
                        }

                        if eng.state.config.mode.isTeamMode {
                            HStack {
                                Text("团队附加分：\(bonus)")
                                Spacer()
                                ForEach([-5, -1, 1, 5], id: \.self) { d in
                                    Button(d > 0 ? "+\(d)" : "\(d)") {
                                        if let err = autoChess.applyGM("\(tName) 附加分 \(bonus + d)") { e in
                                            e.gmSetTeamState(teamIndex: tIdx, bonusScore: bonus + d)
                                        } { notice = err } else { game.revision += 1 }
                                    }.buttonStyle(.bordered)
                                }
                            }
                        }

                        let teamAP = eng.state.mapBoard?.teamProgress[tIdx]?.actionPoints ?? 0
                        HStack {
                            Text("大地图行动点：\(teamAP) / \(AutoChessTeamMapProgress.maxActionPoints)（掷骰消耗 1 点）")
                            Spacer()
                            Button("−1") {
                                _ = autoChess.applyGM("\(tName) 行动点 \(max(0, teamAP - 1))") { e in
                                    e.gmSetTeamActionPoints(teamIndex: tIdx, value: max(0, teamAP - 1))
                                }
                                game.revision += 1
                            }.buttonStyle(.bordered).disabled(teamAP <= 0)
                            Button("+1") {
                                _ = autoChess.applyGM("\(tName) 行动点 \(min(AutoChessTeamMapProgress.maxActionPoints, teamAP + 1))") { e in
                                    e.gmSetTeamActionPoints(teamIndex: tIdx, value: min(AutoChessTeamMapProgress.maxActionPoints, teamAP + 1))
                                }
                                game.revision += 1
                            }.buttonStyle(.bordered).disabled(teamAP >= AutoChessTeamMapProgress.maxActionPoints)
                        }

                        HStack {
                            Text("虚拟羁绊充能：\(charges)（折算领跑阵营 +\(charges / 3) 人）")
                            Spacer()
                            Button("−3") {
                                _ = autoChess.applyGM("\(tName) 羁绊充能 \(max(0, charges - 3))") { e in
                                    e.gmSetTeamState(teamIndex: tIdx, synergyCharges: max(0, charges - 3))
                                }
                                game.revision += 1
                            }.buttonStyle(.bordered).disabled(charges == 0)
                            Button("+3 (+1人)") {
                                _ = autoChess.applyGM("\(tName) 羁绊充能 \(charges + 3)") { e in
                                    e.gmSetTeamState(teamIndex: tIdx, synergyCharges: charges + 3)
                                }
                                game.revision += 1
                            }.buttonStyle(.bordered)
                        }

                        ForEach(AutoChessTeamBlessing.allCases, id: \.self) { blessing in
                            Toggle(blessing.title, isOn: Binding(
                                get: { currentBlessings.contains(blessing) },
                                set: { on in
                                    var list = eng.state.teamBlessings[tIdx, default: []]
                                    if on {
                                        if !list.contains(blessing) { list.append(blessing) }
                                    } else {
                                        list.removeAll { $0 == blessing }
                                    }
                                    _ = autoChess.applyGM("\(tName)\(on ? "开启" : "关闭")\(blessing.title)") { e in
                                        e.gmSetTeamState(teamIndex: tIdx, blessings: list)
                                    }
                                    game.revision += 1
                                }
                            ))
                        }
                    }.glassRow()
                }
            }
        }
    }

    // MARK: - 7. Match Settings

    private var matchConfigSection: some View {
        Section("战局全局设置（即时生效）") {
            if let eng {
                Stepper(
                    "当前关卡：第 \(eng.state.currentStage) / \(eng.state.config.totalStages) 关",
                    value: Binding(
                        get: { eng.state.currentStage },
                        set: { next in
                            _ = autoChess.applyGM("切换至第 \(next) 关") { e in
                                e.gmSetMatchSettings(currentStage: next)
                            }
                            game.revision += 1
                        }
                    ),
                    in: 1...eng.state.config.totalStages
                )

                Stepper(
                    "目标总分 T：\(eng.state.config.targetScore)（当前人均基数 B=\(eng.perStudentBase)，孵蛋间隔 \(eng.eggInterval) 次）",
                    value: Binding(
                        get: { eng.state.config.targetScore },
                        set: { next in
                            _ = autoChess.applyGM("目标总分 T → \(next)") { e in
                                e.gmSetMatchSettings(targetScore: next)
                            }
                            game.revision += 1
                        }
                    ),
                    in: 40...500,
                    step: 10
                )

                Picker("怪物难度", selection: Binding(
                    get: { eng.state.config.difficulty },
                    set: { diff in
                        _ = autoChess.applyGM("难度 → \(diff.title)") { e in
                            e.gmSetMatchSettings(difficulty: diff)
                        }
                        game.revision += 1
                    }
                )) {
                    ForEach(GameDifficulty.allCases, id: \.self) { d in
                        Text("\(d.title)（血量 \(d.healthPercent)%）").tag(d)
                    }
                }
                .pickerStyle(.segmented)

                Picker("地图主题", selection: Binding(
                    get: { eng.state.config.resolvedMapTheme },
                    set: { theme in
                        _ = autoChess.applyGM("主题 → \(theme == .skyIsland ? "天空岛" : "青草林地")") { e in
                            e.gmSetMatchSettings(mapTheme: theme)
                        }
                        game.revision += 1
                    }
                )) {
                    Text("🌿 青草林地").tag(MeadowMapTheme.meadow)
                    Text("☁️ 天空岛").tag(MeadowMapTheme.skyIsland)
                }
                .pickerStyle(.segmented)
            }
        }.glassRow()
    }

    // MARK: - Helpers

    private func reloadSelectedHero() {
        guard let hero = currentHero else { return }
        selectedHeroID = hero.id
        nameText = hero.name
        selectedClassID = hero.classID
        selectedTeamIndex = hero.teamIndex
        scoreText = String(hero.personalScore)
        starValue = hero.star
        xpText = String(hero.xp)
        resonanceValue = hero.resonance
        batteriesValue = hero.batteries
        rageMarkValue = hero.rageMark
        personalGoalValue = hero.reachedPersonalGoal
    }

    private func saveHeroCoreEdits() {
        guard let hero = currentHero else { return }
        guard let parsedScore = Int(scoreText), let parsedXP = Int(xpText) else {
            notice = "积分和 XP 必须是有效整数。"
            return
        }
        let err = autoChess.applyGM("更新 \(nameText) 基础与资源") { e in
            try e.gmSetHeroProfile(
                studentID: hero.id,
                name: nameText,
                classID: selectedClassID,
                teamIndex: selectedTeamIndex,
                catalog: catalog
            )
            e.gmSetHeroResources(
                studentID: hero.id,
                personalScore: parsedScore,
                star: starValue,
                xp: parsedXP,
                resonance: resonanceValue,
                batteries: batteriesValue,
                rageMark: rageMarkValue,
                reachedPersonalGoal: personalGoalValue
            )
        }
        if let err {
            notice = err
        } else {
            reloadSelectedHero()
            notice = "已保存 \(nameText) 的数值与成长配置。"
            game.revision += 1
        }
    }

    private func adjustMinion(hero: AutoChessHero, minion: AutoChessMinion, star: Int? = nil, enhance: Int? = nil, remove: Bool = false) {
        let mName = (try? catalog.monster(minion.species).name) ?? minion.species
        let desc = remove ? "移除 \(hero.name) 的 \(mName)" : "调整 \(hero.name) 的 \(mName)"
        if let err = autoChess.applyGM(desc) { e in
            e.gmAdjustMinion(studentID: hero.id, minionID: minion.id, star: star, enhanceLevel: enhance, remove: remove)
        } {
            notice = err
        } else {
            reloadSelectedHero()
            notice = "已\(desc)。"
            game.revision += 1
        }
    }

    private func setEquipment(hero: AutoChessHero, slot: ItemSlot, itemID: String?, forge: Int) {
        let slotName = slot == .weapon ? "武器" : (slot == .armor ? "防具" : "饰品")
        let itemName = itemID.flatMap { try? catalog.item($0).name } ?? "空"
        if let err = autoChess.applyGM("\(hero.name) \(slotName) → \(itemName) (+\(forge))") { e in
            try e.gmSetEquipment(studentID: hero.id, slot: slot, itemID: itemID, forgeLevel: forge, catalog: catalog)
        } {
            notice = err
        } else {
            reloadSelectedHero()
            notice = "已更新 \(hero.name) 的\(slotName)：\(itemName)（锻造 +\(forge)）。"
            game.revision += 1
        }
    }
}
