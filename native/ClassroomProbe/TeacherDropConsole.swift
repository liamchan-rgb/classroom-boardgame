import SwiftUI
import ClassroomGameCore
import MeadowWorldSupport

/// GM: what a monster in the current fight drops for ONE student. Teammates keep the catalog drops. 保存 applies it as
/// one undoable step.
struct TeacherDropConsole: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @State private var selected: String?
    @State private var student: String?
    @State private var draft: [DropDefinition] = []
    @State private var dirty = false
    @State private var search = ""
    @State private var rarity: ItemRarity?
    @State private var notice = "改动点“保存掉落”后生效，可用 GM 撤销。"

    private var campaign: MeadowCampaignSession? { game.campaign }
    private var catalog: GameCatalog? { campaign?.engine.catalog }
    /// The monsters of the fight that have not paid out yet; outside a fight, those where the selected player stands.
    private var monsters: [GameUnit] {
        guard let c = campaign else { return [] }
        let s = c.engine.state
        if let battle = s.battle {
            return battle.queue.compactMap { s.units[$0] }.filter { $0.kind == .monster && !$0.defeatRewarded }
        }
        let node = s.units[c.selectedPlayerID]?.nodeID
        return s.units.values.filter { $0.kind == .monster && $0.isAlive && $0.nodeID == node }.sorted { $0.id < $1.id }
    }
    private var current: GameUnit? { selected.flatMap { campaign?.engine.state.units[$0] } }
    /// Students in this fight (outside a fight: everyone).
    private var students: [GameUnit] {
        guard let s = campaign?.engine.state else { return [] }
        let inFight = s.battle.map { Set($0.queue) }
        return s.players.filter { inFight?.contains($0.id) ?? true }.sorted { $0.id < $1.id }
    }
    private var studentName: String { student.flatMap { campaign?.engine.state.units[$0]?.shortName } ?? "" }

    var body: some View {
        NavigationStack {
            Form {
                Section(campaign?.engine.state.battle != nil ? "当前战斗中的怪物" : "所在地点的怪物（未开战）") {
                    if monsters.isEmpty {
                        Text("现在没有可以调整掉落的怪物。开战后（或站在有怪物的地点）再来。").foregroundStyle(.secondary)
                    } else {
                        Picker("怪物", selection: $selected) {
                            ForEach(monsters) { m in Text("\(m.name) · \(m.isAlive ? "\(m.health) 生命" : "已倒下")\(m.dropOverrides?.isEmpty == false ? " · 已改" : "")").tag(Optional(m.id)) }
                        }
                        Picker("给谁调", selection: $student) {
                            ForEach(students) { p in Text(p.shortName + (current?.dropOverrides?[p.id] != nil ? " · 已改" : "")).tag(Optional(p.id)) }
                        }
                        Text("只改这位学生自己掷的掉落，队友不受影响。").font(.caption).foregroundStyle(.secondary)
                    }
                    Text(notice).font(.callout).foregroundStyle(.secondary)
                }.glassRow()
                if current != nil {
                    dropsSection
                    addCoinsSection
                    itemsSection
                }
            }
            .glassSheet().navigationTitle("GM · 怪物掉落")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("恢复默认") { apply(nil) }.disabled(student.flatMap { current?.dropOverrides?[$0] } == nil) }
                ToolbarItem(placement: .confirmationAction) { Button("保存掉落") { apply(draft) }.disabled(!dirty || current == nil || student == nil || game.busy) }
            }
            .onAppear {
                if selected == nil { selected = monsters.first?.id }
                if student == nil { student = campaign.flatMap { c in c.engine.state.units[c.selectedPlayerID]?.kind == .player ? c.selectedPlayerID : nil } ?? students.first?.id }
                reload()
            }
            .onChange(of: selected) { _, _ in reload() }
            .onChange(of: student) { _, _ in reload() }
        }
    }

    private var dropsSection: some View {
        Section {
            if draft.isEmpty { Text("不掉落任何东西").foregroundStyle(.secondary) }
            ForEach(Array(draft.enumerated()), id: \.offset) { i, d in
                HStack(spacing: 10) {
                    if let id = d.itemID {
                        let item = try? catalog?.item(id)
                        let r = ItemRarity.of(id, item: item)
                        Image(uiImage: MeadowItemIcon.image(id, item: item)).resizable().interpolation(.none).frame(width: 30, height: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item?.name ?? id).font(.body.bold()).foregroundStyle(Color(uiColor: r.inkColor))
                            Text(r.title).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("数量")
                        Stepper("\(d.count)", value: binding(i, \.count), in: 1...99).fixedSize()
                    } else {
                        Image(systemName: "bitcoinsign.circle.fill").font(.title2).foregroundStyle(.yellow)
                        Text("金币").font(.body.bold())
                        Spacer()
                        ClassroomTextField(placeholder: "金币", text: Binding(get: { String(draft[safe: i]?.coins ?? 0) }, set: { v in
                            guard draft.indices.contains(i) else { return }
                            draft[i].coins = min(9999, max(1, Int(v.filter(\.isNumber)) ?? 1)); dirty = true
                        }), limit: 4, keyboard: .numberPad, alignment: .right).frame(width: 80)
                    }
                    Text("概率")
                    Stepper("\(d.percent)%", value: binding(i, \.percent), in: 0...100, step: 5).fixedSize()
                    Button(role: .destructive) { draft.remove(at: i); dirty = true } label: { Image(systemName: "minus.circle.fill") }.buttonStyle(.borderless)
                }
            }
        } header: {
            Text(current.map { c in "\(c.name) 给 \(studentName) 的掉落" + (student.flatMap { c.dropOverrides?[$0] } == nil ? "（目录默认）" : "（已由 GM 修改）") } ?? "")
        } footer: {
            Text("只对 \(studentName) 生效：每条按概率掷一次，物品和金币都只给 \(studentName)；目录里的金币仍照常平分。概率 100% 为必掉。")
        }.glassRow()
    }

    private var addCoinsSection: some View {
        Section {
            HStack {
                Button { draft.removeAll(); dirty = true } label: { Label("清空（不掉落）", systemImage: "trash") }
                Spacer()
                Button { draft.append(DropDefinition(itemID: nil, coins: 50, percent: 100)); dirty = true } label: { Label("加金币掉落", systemImage: "plus.circle") }
                    .disabled(draft.count >= 12)
            }.buttonStyle(.borderless)
        }.glassRow()
    }

    private var itemsSection: some View {
        Section("加物品（点一下加入，默认 100% 必掉）") {
            Picker("品级", selection: $rarity) {
                Text("全部").tag(ItemRarity?.none)
                ForEach(ItemRarity.allCases.reversed(), id: \.self) { r in Text(r.title).tag(Optional(r)) }
            }.pickerStyle(.segmented)
            ClassroomTextField(placeholder: "搜索装备或补给", text: $search)
            ForEach(items, id: \.id) { item in
                let r = ItemRarity.of(item.id, item: item)
                Button {
                    guard draft.count < 12 else { notice = "掉落最多 12 条。"; return }
                    draft.append(DropDefinition(itemID: item.id, count: 1, percent: 100)); dirty = true
                } label: {
                    HStack(spacing: 10) {
                        Image(uiImage: MeadowItemIcon.image(item.id, item: item)).resizable().interpolation(.none).frame(width: 26, height: 26)
                        Text(item.name).foregroundStyle(Color(uiColor: r.inkColor))
                        Spacer()
                        Text(r.title).font(.caption).foregroundStyle(.secondary)
                        Image(systemName: "plus.circle.fill").foregroundStyle(GameTheme.primary)
                    }
                }.buttonStyle(.plain)
            }
        }.glassRow()
    }

    private var items: [ItemDefinition] {
        guard let catalog else { return [] }
        let key = search.trimmingCharacters(in: .whitespaces).lowercased()
        return catalog.items
            .filter { rarity == nil || ItemRarity.of($0.id, item: $0) == rarity }
            .filter { key.isEmpty || $0.name.lowercased().contains(key) || $0.id.lowercased().contains(key) }
            .sorted { a, b in
                let ra = ItemRarity.of(a.id, item: a), rb = ItemRarity.of(b.id, item: b)
                return ra == rb ? a.name < b.name : ra > rb
            }
    }

    private func binding(_ i: Int, _ key: WritableKeyPath<DropDefinition, Int>) -> Binding<Int> {
        Binding(get: { draft[safe: i]?[keyPath: key] ?? 0 }, set: { v in
            guard draft.indices.contains(i) else { return }
            draft[i][keyPath: key] = v; dirty = true
        })
    }
    private func reload() {
        guard let c = campaign, let id = selected ?? monsters.first?.id, let who = student else { draft = []; dirty = false; return }
        if selected == nil { selected = id }
        draft = c.monsterDrops(id, student: who); dirty = false
    }
    private func apply(_ drops: [DropDefinition]?) {
        guard let c = campaign, let id = selected, let who = student else { return }
        do {
            try c.setMonsterDrops(id, student: who, drops: drops)
            game.revision += 1
            notice = drops == nil ? "\(studentName) 已恢复目录默认掉落。" : "已保存 \(studentName) 的掉落（\(drops!.count) 条），队友不变。"
            reload()
        } catch { notice = error.localizedDescription }
    }
}
