import SwiftUI
import UIKit
import ClassroomGameCore
import MeadowWorldSupport

/// Standalone management sheet for Endless Trial Tower pending heirlooms and class floor records.
/// Works at any time (with or without an open campaign) from the top bar menu and New Map settings.
struct TeacherHeirloomConsole: View {
    var game: MeadowTeacherCoordinator? = nil
    var initialClassFilter: String? = nil
    var store: TowerProgressStore = MeadowMapSettingsViewController.towerStore
    var onChanged: (() -> Void)? = nil
    let onClose: () -> Void

    @State private var data = TowerProgressData()
    @State private var rosters: [ClassRoster] = []
    @State private var scope: ClassScope = .all
    @State private var didInitializeScope = false
    @State private var search = ""
    @State private var notice: String?
    @State private var errorMessage: String?
    @State private var pickerTarget: PickerTarget?
    @State private var editorTarget: EditorTarget?
    @State private var pendingClearRecord: RecordTarget?

    private enum ClassScope: Hashable {
        case all
        case named(String)
        case unclassed

        var className: String? {
            if case let .named(name) = self { return name }
            return nil
        }
    }

    private struct StudentGroup: Identifiable {
        let title: String
        let className: String?
        let rows: [StudentRow]
        var id: String { title }
    }

    private struct StudentRow: Identifiable {
        let className: String?
        let studentName: String
        let tags: [String]
        let matched: HeirloomEntry?

        var isFallback: Bool {
            guard let matched else { return false }
            return TowerProgressStore.normalizedClass(matched.className)
                != TowerProgressStore.normalizedClass(className)
        }

        var id: String { "\(className ?? "")|\(studentName)" }
    }

    private struct PickerTarget: Identifiable {
        let id = UUID()
        let className: String?
        let studentName: String
        let sourceFloor: Int
        let replacingOldEntry: HeirloomEntry?
        let currentItemID: String?
    }

    private struct EditorTarget: Identifiable {
        let id = UUID()
        let existing: HeirloomEntry?
        let defaultClassName: String?
        let defaultStudentName: String
    }

    private struct RecordTarget: Identifiable {
        let key: String
        let label: String
        var id: String { key }
    }

    private var catalog: GameCatalog? {
        game?.campaign?.engine.catalog ?? (try? MeadowCampaignSession.catalog())
    }

    private var tripClassName: String? {
        guard let c = game?.campaign else { return nil }
        if let saved = TowerProgressStore.normalizedClass(c.snapshot.className) { return saved }
        let names = tripStudents.map(\.name)
        return TowerProgressStore.inferClassName(studentNames: names, rosters: rosters)
    }

    private var tripStudents: [GameUnit] {
        game?.campaign?.engine.state.players.filter { !$0.host } ?? []
    }

    private var availableClasses: [String] {
        var names = Set<String>()
        rosters.compactMap { TowerProgressStore.normalizedClass($0.name) }.forEach { names.insert($0) }
        if let tripClassName { names.insert(tripClassName) }
        data.pendingHeirlooms.compactMap { TowerProgressStore.normalizedClass($0.className) }.forEach { names.insert($0) }
        data.recordsByClass.keys.compactMap { TowerProgressStore.normalizedClass($0) }.forEach { names.insert($0) }
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var trimmedSearch: String {
        search.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                headerSection
                studentOverviewSection
                storedEntriesSection
                classRecordsSection
            }
            .glassSheet()
            .navigationTitle("试炼传承装备管理")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { onClose() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editorTarget = EditorTarget(
                            existing: nil,
                            defaultClassName: scope.className ?? tripClassName ?? availableClasses.first,
                            defaultStudentName: ""
                        )
                    } label: {
                        Label("添加传承", systemImage: "plus")
                    }
                    .disabled(catalog == nil)
                }
            }
            .onAppear {
                reload(initializeScope: !didInitializeScope)
            }
            .sheet(item: $pickerTarget) { target in
                if let catalog {
                    HeirloomEquipmentPickerSheet(
                        catalog: catalog,
                        studentName: target.studentName,
                        className: target.className,
                        currentItemID: target.currentItemID,
                        onSelect: { item in
                            applyEquipmentPick(item, target: target, catalog: catalog)
                        },
                        onCancel: { pickerTarget = nil }
                    )
                }
            }
            .sheet(item: $editorTarget) { target in
                if let catalog {
                    HeirloomEntryEditorSheet(
                        store: store,
                        catalog: catalog,
                        rosters: rosters,
                        availableClasses: availableClasses,
                        existing: target.existing,
                        defaultClassName: target.defaultClassName,
                        defaultStudentName: target.defaultStudentName,
                        onSaved: { saved, replaced in
                            editorTarget = nil
                            let clsLabel = saved.className ?? "无班级"
                            let itemName = (try? catalog.item(saved.itemID).name) ?? saved.itemID
                            notice = replaced
                                ? "已更新 \(clsLabel) · \(saved.studentName) 的继承装备：\(itemName)。"
                                : "已为 \(clsLabel) · \(saved.studentName) 设置继承装备：\(itemName)。"
                            errorMessage = nil
                            reload()
                            onChanged?()
                        },
                        onCancel: { editorTarget = nil }
                    )
                }
            }
            .alert(item: $pendingClearRecord) { target in
                Alert(
                    title: Text("清除「\(target.label)」的试炼纪录？"),
                    message: Text("只清空该班级的历史最高层数纪录，待领传承装备不受影响。"),
                    primaryButton: .destructive(Text("清除")) {
                        clearClassRecord(target)
                    },
                    secondaryButton: .cancel(Text("取消"))
                )
            }
        }
    }

    // MARK: - Sections

    private var headerSection: some View {
        Section {
            HStack(spacing: 12) {
                Text("筛选班级").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("筛选班级", selection: $scope) {
                    Text("全部").tag(ClassScope.all)
                    ForEach(availableClasses, id: \.self) { cls in
                        Text(cls + (cls == tripClassName ? "（当前行程）" : "")).tag(ClassScope.named(cls))
                    }
                    Text("无班级").tag(ClassScope.unclassed)
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            ClassroomTextField(placeholder: "搜索学生姓名、装备或班级", text: $search, limit: 40)
            Text("试炼传承为单局纯装备：下次开新地图时自动为对应学生穿戴并核销，原有同槽位装备会放回个人行囊。")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(GameTheme.primary)
            }
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(GameTheme.danger)
            }
        }
        .glassRow()
    }

    private var studentOverviewSection: some View {
        let groups = buildStudentGroups()
        return Group {
            if groups.isEmpty {
                Section("按学生查看") {
                    Text(trimmedSearch.isEmpty
                         ? "暂无已保存的班级名单，也没有进行中的学生；点右上角「添加传承」可直接为学生分配装备。"
                         : "没有匹配「\(trimmedSearch)」的学生。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .glassRow()
            } else {
                ForEach(groups) { group in
                    Section {
                        ForEach(group.rows) { row in
                            studentRowView(row)
                        }
                    } header: {
                        HStack {
                            Text("学生视图 · \(group.title)")
                            Spacer()
                            Text("\(group.rows.filter { $0.matched != nil }.count)/\(group.rows.count) 已配传承")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .glassRow()
                }
            }
        }
    }

    private var storedEntriesSection: some View {
        let entries = filteredRawEntries()
        return Section {
            if entries.isEmpty {
                Text(trimmedSearch.isEmpty ? "当前筛选下没有待领取的继承装备条目。" : "没有符合搜索条件的传承条目。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(entries) { entry in
                    rawEntryRowView(entry)
                }
            }
        } header: {
            HStack {
                Text("全部待领传承条目（\(entries.count)）")
                Spacer()
                if !data.pendingHeirlooms.isEmpty {
                    Text("含跨班与无班级记录")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .glassRow()
    }

    private var classRecordsSection: some View {
        let records = filteredRecords()
        return Section("试炼塔班级最高纪录") {
            if records.isEmpty {
                Text("暂无试炼塔通关纪录。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(records, id: \.key) { item in
                    let label = item.key.isEmpty ? "无班级 / 散客" : item.key
                    HStack(spacing: 10) {
                        Image(systemName: "trophy.fill")
                            .foregroundStyle(Color(red: 0.88, green: 0.52, blue: 0.06))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(label).font(.body.weight(.semibold))
                                Text("最高第 \(item.record.bestFloor) 层")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Capsule().fill(Color.orange.opacity(0.16)))
                                    .foregroundStyle(Color(red: 0.72, green: 0.36, blue: 0.02))
                            }
                            Text("\(item.record.bestDifficulty.title)难度 · \(formatDate(item.record.bestFloorAt))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            pendingClearRecord = RecordTarget(key: item.key, label: label)
                        } label: {
                            Label("清除纪录", systemImage: "trash")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .glassRow()
    }

    // MARK: - Row Views

    @ViewBuilder
    private func studentRowView(_ row: StudentRow) -> some View {
        let entry = row.matched
        let itemDef = entry.flatMap { try? catalog?.item($0.itemID) }
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(row.studentName)
                        .font(.body.weight(.semibold))
                    ForEach(row.tags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(GameTheme.primary.opacity(0.12)))
                            .foregroundStyle(GameTheme.primary)
                    }
                }
                if let entry {
                    equipmentInlineSummary(entry: entry, item: itemDef, fallbackFromClass: row.isFallback ? (entry.className ?? "无班级") : nil)
                } else {
                    Text("暂无继承装备")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            if let entry {
                Button {
                    pickerTarget = PickerTarget(
                        className: row.className ?? entry.className,
                        studentName: row.studentName,
                        sourceFloor: entry.sourceFloor,
                        replacingOldEntry: entry,
                        currentItemID: entry.itemID
                    )
                } label: {
                    Text("换装备")
                }
                .buttonStyle(.bordered)
                .disabled(catalog == nil)

                Button {
                    editorTarget = EditorTarget(
                        existing: entry,
                        defaultClassName: entry.className ?? row.className,
                        defaultStudentName: entry.studentName
                    )
                } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(.bordered)
                .disabled(catalog == nil)

                Button(role: .destructive) {
                    removeEntry(entry)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.bordered)
            } else {
                Button {
                    pickerTarget = PickerTarget(
                        className: row.className,
                        studentName: row.studentName,
                        sourceFloor: 0,
                        replacingOldEntry: nil,
                        currentItemID: nil
                    )
                } label: {
                    Label("分配装备", systemImage: "plus.circle")
                }
                .buttonStyle(.borderedProminent)
                .tint(GameTheme.primary)
                .disabled(catalog == nil)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func rawEntryRowView(_ entry: HeirloomEntry) -> some View {
        let itemDef = try? catalog?.item(entry.itemID)
        HStack(spacing: 10) {
            PixelItemIconView(itemID: entry.itemID, item: itemDef, size: 38)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 8).fill(raritySurfaceColor(entry.itemID, item: itemDef)))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.studentName)
                        .font(.body.weight(.semibold))
                    Text(entry.className ?? "无班级")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(entry.className == nil ? Color.orange.opacity(0.16) : GameTheme.primary.opacity(0.12)))
                        .foregroundStyle(entry.className == nil ? Color(red: 0.72, green: 0.36, blue: 0.02) : GameTheme.primary)
                    Text(formatDate(entry.earnedAt))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                equipmentNameAndStats(itemID: entry.itemID, item: itemDef, sourceFloor: entry.sourceFloor)
            }

            Spacer(minLength: 8)

            Button {
                pickerTarget = PickerTarget(
                    className: entry.className,
                    studentName: entry.studentName,
                    sourceFloor: entry.sourceFloor,
                    replacingOldEntry: entry,
                    currentItemID: entry.itemID
                )
            } label: {
                Text("换装备")
            }
            .buttonStyle(.bordered)
            .disabled(catalog == nil)

            Button {
                editorTarget = EditorTarget(
                    existing: entry,
                    defaultClassName: entry.className,
                    defaultStudentName: entry.studentName
                )
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.bordered)
            .disabled(catalog == nil)

            Button(role: .destructive) {
                removeEntry(entry)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func equipmentInlineSummary(entry: HeirloomEntry, item: ItemDefinition?, fallbackFromClass: String?) -> some View {
        HStack(spacing: 8) {
            PixelItemIconView(itemID: entry.itemID, item: item, size: 32)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 7).fill(raritySurfaceColor(entry.itemID, item: item)))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    equipmentNameAndStats(itemID: entry.itemID, item: item, sourceFloor: entry.sourceFloor)
                    if let fallbackFromClass {
                        Text("来自\(fallbackFromClass)")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(Color.orange.opacity(0.16)))
                            .foregroundStyle(Color(red: 0.72, green: 0.36, blue: 0.02))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func equipmentNameAndStats(itemID: String, item: ItemDefinition?, sourceFloor: Int) -> some View {
        let rarity = MeadowItemRarity.of(itemID, item: item)
        let stat = item.map(ItemRarity.shortStat) ?? ""
        let slotText = HeirloomDisplayHelper.slotTitle(item?.slot)
        let floorText = sourceFloor > 0 ? "第\(sourceFloor)层" : "手动指定"
        HStack(spacing: 5) {
            Text(rarity.title)
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(Capsule().fill(Color(uiColor: rarity.badgeColor)))
            Text(item?.name ?? itemID)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color(uiColor: rarity.inkColor))
            Text("· \(slotText)" + (stat.isEmpty ? "" : " · \(stat)") + " · \(floorText)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    // MARK: - Data & Mutations

    private func reload(initializeScope: Bool = false) {
        rosters = (try? MeadowMapSettingsViewController.rosterStore.all()) ?? []
        do {
            data = try store.load()
            if errorMessage?.hasPrefix("读取") == true { errorMessage = nil }
        } catch {
            errorMessage = "读取传承存档失败：" + error.localizedDescription
        }
        guard initializeScope else { return }
        didInitializeScope = true
        if let initial = TowerProgressStore.normalizedClass(initialClassFilter) {
            scope = .named(initial)
        } else if let trip = tripClassName {
            scope = .named(trip)
        } else if rosters.count == 1, availableClasses.count == 1 {
            scope = .named(rosters[0].name)
        } else {
            scope = .all
        }
    }

    private func applyEquipmentPick(_ item: ItemDefinition, target: PickerTarget, catalog: GameCatalog) {
        do {
            let saved = try store.setHeirloom(
                className: target.className,
                studentName: target.studentName,
                itemID: item.id,
                sourceFloor: target.sourceFloor,
                catalog: catalog,
                replacingOldEntry: target.replacingOldEntry
            )
            pickerTarget = nil
            let clsLabel = saved.className ?? "无班级"
            notice = "已为 \(clsLabel) · \(saved.studentName) 分配「\(item.name)」。"
            errorMessage = nil
            reload()
            onChanged?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func removeEntry(_ entry: HeirloomEntry) {
        do {
            let removed = try store.removeHeirloom(className: entry.className, studentName: entry.studentName)
            let clsLabel = entry.className ?? "无班级"
            let itemName = (try? catalog?.item(entry.itemID).name) ?? entry.itemID
            notice = removed ? "已移除 \(clsLabel) · \(entry.studentName) 的「\(itemName)」。" : "未找到要移除的传承条目。"
            errorMessage = nil
            reload()
            onChanged?()
        } catch {
            errorMessage = "移除失败：" + error.localizedDescription
        }
    }

    private func clearClassRecord(_ target: RecordTarget) {
        do {
            let removed = try store.removeClassRecord(className: target.key.isEmpty ? nil : target.key)
            notice = removed ? "已清除「\(target.label)」的试炼塔最高层纪录。" : "该班级暂无纪录。"
            errorMessage = nil
            reload()
            onChanged?()
        } catch {
            errorMessage = "清除纪录失败：" + error.localizedDescription
        }
    }

    // MARK: - Query Builders

    private func buildStudentGroups() -> [StudentGroup] {
        guard let catalog else { return [] }
        switch scope {
        case .named(let cls):
            return [studentGroup(forClass: cls, title: cls + (cls == tripClassName ? "（当前行程）" : ""), catalog: catalog)]
                .filter { !$0.rows.isEmpty }
        case .unclassed:
            return [studentGroup(forClass: nil, title: tripStudents.isEmpty ? "无班级" : "当前行程 / 无班级", catalog: catalog)]
                .filter { !$0.rows.isEmpty }
        case .all:
            var groups: [StudentGroup] = availableClasses.compactMap { cls in
                let g = studentGroup(forClass: cls, title: cls + (cls == tripClassName ? "（当前行程）" : ""), catalog: catalog)
                return g.rows.isEmpty ? nil : g
            }
            let unclassed = studentGroup(forClass: nil, title: "无班级", catalog: catalog)
            if !unclassed.rows.isEmpty { groups.append(unclassed) }
            return groups
        }
    }

    private func studentGroup(forClass className: String?, title: String, catalog: GameCatalog) -> StudentGroup {
        let normalizedClass = TowerProgressStore.normalizedClass(className)
        let rosterStudents: [String] = {
            guard let normalizedClass,
                  let hit = rosters.first(where: { TowerProgressStore.normalizedClass($0.name) == normalizedClass }) else { return [] }
            return hit.students.map(\.name)
        }()
        let activeTripMatches = (normalizedClass != nil && normalizedClass == tripClassName)
            || (normalizedClass == nil && !tripStudents.isEmpty && tripClassName == nil)
        let activeTripNames = activeTripMatches ? tripStudents.map(\.name) : []
        let storedNames = data.pendingHeirlooms
            .filter { TowerProgressStore.normalizedClass($0.className) == normalizedClass }
            .map(\.studentName)

        var seen = Set<String>()
        var orderedNames: [String] = []
        for raw in rosterStudents + activeTripNames + storedNames {
            let clean = TowerProgressStore.normalizedStudent(raw)
            guard !clean.isEmpty, seen.insert(clean).inserted else { continue }
            orderedNames.append(clean)
        }

        let rosterSet = Set(rosterStudents.map(TowerProgressStore.normalizedStudent))
        let tripSet = Set(activeTripNames.map(TowerProgressStore.normalizedStudent))
        let resolved = (try? store.previewHeirlooms(className: normalizedClass, studentNames: orderedNames, catalog: catalog)) ?? [:]

        var rows: [StudentRow] = []
        for (idx, studentName) in orderedNames.enumerated() {
            let entry = resolved[idx]
            let itemName = entry.flatMap { try? catalog.item($0.itemID).name }
            guard matchesSearch(
                studentName: studentName,
                className: normalizedClass ?? "无班级",
                itemName: itemName,
                itemID: entry?.itemID
            ) else { continue }

            var tags: [String] = []
            if rosterSet.contains(studentName) { tags.append("花名册") }
            if tripSet.contains(studentName) { tags.append("在途") }
            rows.append(StudentRow(className: normalizedClass, studentName: studentName, tags: tags, matched: entry))
        }
        return StudentGroup(title: title, className: normalizedClass, rows: rows)
    }

    private func filteredRawEntries() -> [HeirloomEntry] {
        data.pendingHeirlooms
            .filter { entry in
                let cls = TowerProgressStore.normalizedClass(entry.className)
                switch scope {
                case .all: break
                case .named(let target): guard cls == target else { return false }
                case .unclassed: guard cls == nil else { return false }
                }
                let itemName = try? catalog?.item(entry.itemID).name
                return matchesSearch(
                    studentName: entry.studentName,
                    className: cls ?? "无班级",
                    itemName: itemName,
                    itemID: entry.itemID
                )
            }
            .sorted { lhs, rhs in
                let lc = lhs.className ?? ""
                let rc = rhs.className ?? ""
                if lc != rc { return lc.localizedStandardCompare(rc) == .orderedAscending }
                return lhs.studentName.localizedStandardCompare(rhs.studentName) == .orderedAscending
            }
    }

    private func filteredRecords() -> [(key: String, record: ClassTowerRecord)] {
        data.recordsByClass
            .compactMap { key, record -> (key: String, record: ClassTowerRecord)? in
                let normalized = TowerProgressStore.normalizedClass(key)
                switch scope {
                case .all: break
                case .named(let target): guard normalized == target else { return nil }
                case .unclassed: guard normalized == nil else { return nil }
                }
                if !trimmedSearch.isEmpty {
                    let label = normalized ?? "无班级"
                    guard label.localizedCaseInsensitiveContains(trimmedSearch) else { return nil }
                }
                return (key, record)
            }
            .sorted {
                if $0.record.bestFloor != $1.record.bestFloor { return $0.record.bestFloor > $1.record.bestFloor }
                return $0.key.localizedStandardCompare($1.key) == .orderedAscending
            }
    }

    private func matchesSearch(studentName: String, className: String, itemName: String?, itemID: String?) -> Bool {
        let q = trimmedSearch
        guard !q.isEmpty else { return true }
        return studentName.localizedCaseInsensitiveContains(q)
            || className.localizedCaseInsensitiveContains(q)
            || (itemName?.localizedCaseInsensitiveContains(q) == true)
            || (itemID?.localizedCaseInsensitiveContains(q) == true)
    }

    private func raritySurfaceColor(_ itemID: String, item: ItemDefinition?) -> Color {
        let rarity = MeadowItemRarity.of(itemID, item: item)
        return rarity == .common ? Color.gray.opacity(0.10) : Color(uiColor: rarity.color).opacity(0.16)
    }

    private func formatDate(_ date: Date) -> String {
        date.formatted(.dateTime.month().day().hour().minute())
    }
}

// MARK: - Equipment Picker Sheet (Pure Equipment Only)

private struct HeirloomEquipmentPickerSheet: View {
    let catalog: GameCatalog
    let studentName: String
    let className: String?
    let currentItemID: String?
    let onSelect: (ItemDefinition) -> Void
    let onCancel: () -> Void

    @State private var slotFilter: SlotFilter = .all
    @State private var rarityFilter: RarityFilter = .all
    @State private var search = ""

    private enum SlotFilter: String, CaseIterable {
        case all = "全部"
        case weapon = "武器"
        case armor = "护甲"
        case accessory = "饰品"

        func matches(_ item: ItemDefinition) -> Bool {
            switch self {
            case .all: return true
            case .weapon: return item.slot == .weapon
            case .armor: return item.slot == .armor
            case .accessory: return item.slot == .accessory
            }
        }
    }

    private enum RarityFilter: Int, CaseIterable {
        case all = -1
        case legendary = 3
        case epic = 2
        case rare = 1
        case common = 0

        var title: String {
            switch self {
            case .all: return "全品质"
            case .legendary: return "传说"
            case .epic: return "史诗"
            case .rare: return "稀有"
            case .common: return "普通"
            }
        }

        func matches(_ item: ItemDefinition) -> Bool {
            self == .all || MeadowItemRarity.of(item.id, item: item).rawValue == rawValue
        }
    }

    private var setNamesByID: [String: String] {
        Dictionary(uniqueKeysWithValues: catalog.sets.map { ($0.id, $0.name) })
    }

    private var filteredItems: [ItemDefinition] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return catalog.items
            .filter { item in
                guard item.kind == .equipment, item.slot != nil else { return false }
                guard slotFilter.matches(item), rarityFilter.matches(item) else { return false }
                guard !q.isEmpty else { return true }
                let setName = item.setID.flatMap { setNamesByID[$0] } ?? ""
                return item.name.localizedCaseInsensitiveContains(q)
                    || item.id.localizedCaseInsensitiveContains(q)
                    || setName.localizedCaseInsensitiveContains(q)
            }
            .sorted { lhs, rhs in
                let lr = MeadowItemRarity.of(lhs.id, item: lhs)
                let rr = MeadowItemRarity.of(rhs.id, item: rhs)
                if lr != rr { return lr > rr }
                let ls = lhs.slot?.rawValue ?? ""
                let rs = rhs.slot?.rawValue ?? ""
                if ls != rs { return ls < rs }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 8) {
                        Text("目标学生：")
                            .foregroundStyle(.secondary)
                        Text(studentName.isEmpty ? "新学生" : studentName)
                            .font(.headline)
                        Text(className ?? "无班级")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(GameTheme.primary.opacity(0.12)))
                            .foregroundStyle(GameTheme.primary)
                    }
                    Picker("部位", selection: $slotFilter) {
                        ForEach(SlotFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("品质", selection: $rarityFilter) {
                        ForEach(RarityFilter.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    ClassroomTextField(placeholder: "搜索装备名称或套装名称", text: $search, limit: 40)
                }
                .glassRow()

                Section("可选纯装备（\(filteredItems.count) 件）") {
                    if filteredItems.isEmpty {
                        Text("没有符合条件的装备。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(filteredItems) { item in
                            equipmentRow(item)
                        }
                    }
                }
                .glassRow()
            }
            .glassSheet()
            .navigationTitle("选择继承装备")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { onCancel() }
                }
            }
        }
    }

    @ViewBuilder
    private func equipmentRow(_ item: ItemDefinition) -> some View {
        let rarity = MeadowItemRarity.of(item.id, item: item)
        let selected = item.id == currentItemID
        let setName = item.setID.flatMap { setNamesByID[$0] }
        let details = HeirloomDisplayHelper.detailedStats(item)
        Button {
            onSelect(item)
        } label: {
            HStack(spacing: 10) {
                PixelItemIconView(itemID: item.id, item: item, size: 40)
                    .frame(width: 40, height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(rarity == .common ? Color.gray.opacity(0.10) : Color(uiColor: rarity.color).opacity(0.16))
                    )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(rarity.title)
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Capsule().fill(Color(uiColor: rarity.badgeColor)))
                        Text(item.name)
                            .font(.body.weight(.bold))
                            .foregroundStyle(Color(uiColor: rarity.inkColor))
                        if let setName {
                            Text("套装·\(setName)")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(Color(uiColor: rarity.badgeColor).opacity(0.15)))
                                .foregroundStyle(Color(uiColor: rarity.inkColor))
                        }
                    }
                    Text(HeirloomDisplayHelper.slotTitle(item.slot) + (details.isEmpty ? "" : " · \(details)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(GameTheme.primary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Full Entry Editor / Creator Sheet

private struct HeirloomEntryEditorSheet: View {
    let store: TowerProgressStore
    let catalog: GameCatalog
    let rosters: [ClassRoster]
    let availableClasses: [String]
    let existing: HeirloomEntry?
    let defaultClassName: String?
    let defaultStudentName: String
    let onSaved: (HeirloomEntry, Bool) -> Void
    let onCancel: () -> Void

    private enum ClassChoice: Hashable {
        case unclassed
        case existing(String)
        case custom
    }

    @State private var classChoice: ClassChoice = .unclassed
    @State private var customClassName = ""
    @State private var studentName = ""
    @State private var selectedItemID = ""
    @State private var sourceFloor = 0
    @State private var showItemPicker = false
    @State private var errorNotice: String?

    private var effectiveClassName: String? {
        switch classChoice {
        case .unclassed: return nil
        case .existing(let name): return TowerProgressStore.normalizedClass(name)
        case .custom: return TowerProgressStore.normalizedClass(customClassName)
        }
    }

    private var selectedRosterStudents: [String] {
        guard let cls = effectiveClassName,
              let roster = rosters.first(where: { TowerProgressStore.normalizedClass($0.name) == cls }) else { return [] }
        return roster.students.map(\.name).filter { !TowerProgressStore.normalizedStudent($0).isEmpty }
    }

    private var selectedItem: ItemDefinition? {
        try? catalog.item(selectedItemID)
    }

    private var canSave: Bool {
        !TowerProgressStore.normalizedStudent(studentName).isEmpty
            && selectedItem?.kind == .equipment
            && selectedItem?.slot != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("归属学生与班级") {
                    Picker("班级", selection: $classChoice) {
                        Text("无班级（通用）").tag(ClassChoice.unclassed)
                        ForEach(availableClasses, id: \.self) { cls in
                            Text(cls).tag(ClassChoice.existing(cls))
                        }
                        Text("自定义班级名…").tag(ClassChoice.custom)
                    }
                    if classChoice == .custom {
                        ClassroomTextField(placeholder: "输入班级名，例如：三二班", text: $customClassName, limit: 40)
                    }
                    ClassroomTextField(placeholder: "学生姓名（必填）", text: $studentName, limit: 24)
                    if !selectedRosterStudents.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(selectedRosterStudents, id: \.self) { name in
                                    let picked = TowerProgressStore.normalizedStudent(studentName) == TowerProgressStore.normalizedStudent(name)
                                    Button(name) { studentName = name }
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 10).padding(.vertical, 5)
                                        .background(Capsule().fill(picked ? GameTheme.primary : GameTheme.primary.opacity(0.12)))
                                        .foregroundStyle(picked ? .white : GameTheme.primary)
                                        .buttonStyle(.borderless)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .glassRow()

                Section("继承装备与来源层数") {
                    Button {
                        showItemPicker = true
                    } label: {
                        HStack(spacing: 10) {
                            if let item = selectedItem {
                                let rarity = MeadowItemRarity.of(item.id, item: item)
                                let details = HeirloomDisplayHelper.detailedStats(item)
                                PixelItemIconView(itemID: item.id, item: item, size: 42)
                                    .frame(width: 42, height: 42)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(uiColor: rarity.color).opacity(0.16)))
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(rarity.title)
                                            .font(.caption2.weight(.heavy))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 6).padding(.vertical, 1)
                                            .background(Capsule().fill(Color(uiColor: rarity.badgeColor)))
                                        Text(item.name)
                                            .font(.body.weight(.bold))
                                            .foregroundStyle(Color(uiColor: rarity.inkColor))
                                    }
                                    Text(HeirloomDisplayHelper.slotTitle(item.slot) + (details.isEmpty ? "" : " · \(details)"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                Image(systemName: "shield.lefthalf.filled")
                                    .font(.title2)
                                    .foregroundStyle(GameTheme.primary)
                                Text("点击选择一件继承装备…")
                                    .foregroundStyle(GameTheme.ink)
                            }
                            Spacer()
                            Text("更换")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(GameTheme.primary)
                        }
                    }
                    .buttonStyle(.plain)

                    Stepper(value: $sourceFloor, in: 0...99) {
                        HStack {
                            Text("掉落层数记录")
                            Spacer()
                            Text(sourceFloor == 0 ? "手动指定" : "第 \(sourceFloor) 层")
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let errorNotice {
                        Label(errorNotice, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout)
                            .foregroundStyle(GameTheme.danger)
                    }
                }
                .glassRow()
            }
            .glassSheet()
            .navigationTitle(existing == nil ? "添加继承装备" : "编辑继承装备")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { onCancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear { populateInitialValues() }
            .sheet(isPresented: $showItemPicker) {
                HeirloomEquipmentPickerSheet(
                    catalog: catalog,
                    studentName: studentName,
                    className: effectiveClassName,
                    currentItemID: selectedItemID,
                    onSelect: { item in
                        selectedItemID = item.id
                        showItemPicker = false
                    },
                    onCancel: { showItemPicker = false }
                )
            }
        }
    }

    private func populateInitialValues() {
        let initialClass = TowerProgressStore.normalizedClass(existing?.className ?? defaultClassName)
        if let initialClass {
            if availableClasses.contains(initialClass) {
                classChoice = .existing(initialClass)
            } else {
                classChoice = .custom
                customClassName = initialClass
            }
        } else {
            classChoice = .unclassed
        }
        studentName = existing?.studentName ?? defaultStudentName
        sourceFloor = existing?.sourceFloor ?? 0
        if let id = existing?.itemID {
            selectedItemID = id
        } else if let firstEquip = catalog.items.first(where: { $0.kind == .equipment && $0.slot != nil }) {
            selectedItemID = firstEquip.id
        }
    }

    private func save() {
        do {
            let entry = try store.setHeirloom(
                className: effectiveClassName,
                studentName: studentName,
                itemID: selectedItemID,
                sourceFloor: sourceFloor,
                catalog: catalog,
                replacingOldEntry: existing
            )
            onSaved(entry, existing != nil)
        } catch {
            errorNotice = error.localizedDescription
        }
    }
}

// MARK: - Display Formatting Helpers

private enum HeirloomDisplayHelper {
    static func slotTitle(_ slot: ItemSlot?) -> String {
        switch slot {
        case .weapon?: return "武器"
        case .armor?: return "护甲"
        case .accessory?: return "饰品"
        case nil: return "装备"
        }
    }

    static func detailedStats(_ item: ItemDefinition) -> String {
        var parts: [String] = []
        if let attack = item.attack {
            parts.append("攻击 \(attack.dice.label)（距\(attack.range)）")
        }
        let a = item.attributes
        if a.maximumHealth != 0 { parts.append("生命+\(a.maximumHealth)") }
        if a.damage != 0 { parts.append("伤害+\(a.damage)") }
        if a.baseAP != 0 { parts.append("行动+\(a.baseAP)") }
        if a.maximumAP != 0 { parts.append("上限+\(a.maximumAP)") }
        if a.range != 0 { parts.append("射程+\(a.range)") }
        return parts.joined(separator: " · ")
    }
}
