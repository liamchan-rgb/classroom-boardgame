import Foundation
import ClassroomGameCore

/// Historical best floor record per class roster.
public struct ClassTowerRecord: Codable, Equatable {
    public var bestFloor: Int
    public var bestFloorAt: Date
    public var bestDifficulty: GameDifficulty
    public init(bestFloor: Int, bestFloorAt: Date, bestDifficulty: GameDifficulty) {
        self.bestFloor = bestFloor
        self.bestFloorAt = bestFloorAt
        self.bestDifficulty = bestDifficulty
    }
}

/// Single-trip heirloom equipment locked for a student's next new map (`kind == .equipment` only).
public struct HeirloomEntry: Codable, Equatable, Identifiable {
    public var className: String?
    public var studentName: String
    public var itemID: String
    public var sourceFloor: Int
    public var earnedAt: Date
    public var id: String { "\(className ?? "")|\(studentName)" }

    public init(className: String?, studentName: String, itemID: String, sourceFloor: Int, earnedAt: Date) {
        self.className = className
        self.studentName = studentName
        self.itemID = itemID
        self.sourceFloor = sourceFloor
        self.earnedAt = earnedAt
    }
}

public struct TowerProgressData: Codable, Equatable {
    public var recordsByClass: [String: ClassTowerRecord]
    public var pendingHeirlooms: [HeirloomEntry]

    public init(recordsByClass: [String: ClassTowerRecord] = [:], pendingHeirlooms: [HeirloomEntry] = []) {
        self.recordsByClass = recordsByClass
        self.pendingHeirlooms = pendingHeirlooms
    }
}

/// Atomic persistence for Endless Trial Tower records and single-use pending heirlooms
/// (`~/Library/Application Support/ClassroomMeadow/tower-heirlooms-v1.json`).
public struct TowerProgressStore {
    public let url: URL

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClassroomMeadow/tower-heirlooms-v1.json")
    }

    public init(url: URL = TowerProgressStore.defaultURL) {
        self.url = url
    }

    public static func normalizedClass(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(40))
    }

    public static func normalizedClassKey(_ raw: String?) -> String {
        normalizedClass(raw) ?? ""
    }

    public static func normalizedStudent(_ raw: String) -> String {
        String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
    }

    public func load() throws -> TowerProgressData {
        guard FileManager.default.fileExists(atPath: url.path) else { return TowerProgressData() }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(TowerProgressData.self, from: data)
    }

    public func save(_ data: TowerProgressData) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(data).write(to: url, options: .atomic)
    }

    public func bestRecord(className: String?) throws -> ClassTowerRecord? {
        try load().recordsByClass[Self.normalizedClassKey(className)]
    }

    /// Which pending entry a student on the new map gets: the same class first, then an entry saved without a class
    /// (the tower was played in a trip started without picking a class); with no class chosen now, any class (newest).
    static func matchIndex(in entries: [HeirloomEntry], className: String?, student: String) -> Int? {
        let cls = normalizedClass(className)
        let named = entries.indices.filter { normalizedStudent(entries[$0].studentName) == student }
        func newest(_ ids: [Int]) -> Int? { ids.max { entries[$0].earnedAt < entries[$1].earnedAt } }
        if let exact = newest(named.filter { normalizedClass(entries[$0].className) == cls }) { return exact }
        if cls != nil { return newest(named.filter { normalizedClass(entries[$0].className) == nil }) }
        return newest(named)
    }

    /// Other entries a later match for `className` would fall back to (cleared on redemption so the item stays single-use).
    static func shadowed(_ entry: HeirloomEntry, className: String?, student: String) -> Bool {
        guard normalizedStudent(entry.studentName) == student else { return false }
        let own = normalizedClass(entry.className)
        return own == nil || own == normalizedClass(className)
    }

    /// The class a trip belongs to when it was started without picking one: the only saved class whose roster
    /// contains every student of the trip.
    public static func inferClassName(studentNames: [String], rosters: [ClassRoster]) -> String? {
        let names = Set(studentNames.map(normalizedStudent).filter { !$0.isEmpty })
        guard !names.isEmpty else { return nil }
        let hits = rosters.filter { roster in
            names.isSubset(of: Set(roster.students.map { normalizedStudent($0.name) }))
        }
        return hits.count == 1 ? hits[0].name : nil
    }

    private static func validatedEquipment(_ id: String, _ catalog: GameCatalog) throws -> ItemDefinition {
        let item = try catalog.item(id)
        guard item.kind == .equipment, item.slot != nil else {
            throw GameError("试炼传承仅限纯装备（\(item.name) 不是装备）。")
        }
        return item
    }

    private static func isEquipment(_ id: String, _ catalog: GameCatalog) -> Bool {
        (try? validatedEquipment(id, catalog)) != nil
    }

    public func pendingHeirloom(className: String?, studentName: String, catalog: GameCatalog) throws -> HeirloomEntry? {
        let student = Self.normalizedStudent(studentName)
        guard !student.isEmpty else { return nil }
        let data = try load()
        guard let i = Self.matchIndex(in: data.pendingHeirlooms, className: className, student: student) else { return nil }
        let found = data.pendingHeirlooms[i]
        return Self.isEquipment(found.itemID, catalog) ? found : nil
    }

    /// Saves the class record (if improved) and overwrites each student's pending single-use heirloom pick.
    /// Returns `true` when the reached floor sets a new class record.
    @discardableResult
    public func recordSettlement(
        className: String?,
        reachedFloor: Int,
        difficulty: GameDifficulty,
        picks: [(studentName: String, itemID: String, sourceFloor: Int)],
        catalog: GameCatalog,
        at: Date = Date()
    ) throws -> Bool {
        for pick in picks { _ = try Self.validatedEquipment(pick.itemID, catalog) }
        var data = try load()
        let cls = Self.normalizedClass(className)
        let classKey = Self.normalizedClassKey(cls)
        let existingBest = data.recordsByClass[classKey]?.bestFloor ?? 0
        let newBest = reachedFloor > existingBest
        if newBest {
            data.recordsByClass[classKey] = ClassTowerRecord(
                bestFloor: reachedFloor,
                bestFloorAt: at,
                bestDifficulty: difficulty
            )
        }
        for pick in picks {
            let cleanName = Self.normalizedStudent(pick.studentName)
            guard !cleanName.isEmpty else { continue }
            // The new pick replaces the old one, including an old pick saved without a class (else it would come back later).
            data.pendingHeirlooms.removeAll {
                Self.normalizedStudent($0.studentName) == cleanName
                    && (Self.normalizedClass($0.className) == cls || Self.normalizedClass($0.className) == nil)
            }
            data.pendingHeirlooms.append(HeirloomEntry(
                className: cls,
                studentName: cleanName,
                itemID: pick.itemID,
                sourceFloor: pick.sourceFloor,
                earnedAt: at
            ))
        }
        try save(data)
        return newBest
    }

    /// Finds matching pending heirlooms by student row index (`0..<studentNames.count`) without consuming them.
    /// A name that appears twice only matches on its first row (one item, one student).
    public func previewHeirlooms(className: String?, studentNames: [String], catalog: GameCatalog) throws -> [Int: HeirloomEntry] {
        let data = try load()
        var matches: [Int: HeirloomEntry] = [:]
        var seen = Set<String>()
        for (idx, rawName) in studentNames.enumerated() {
            let name = Self.normalizedStudent(rawName)
            guard !name.isEmpty, seen.insert(name).inserted else { continue }
            if let i = Self.matchIndex(in: data.pendingHeirlooms, className: className, student: name),
               Self.isEquipment(data.pendingHeirlooms[i].itemID, catalog) {
                matches[idx] = data.pendingHeirlooms[i]
            }
        }
        return matches
    }

    /// Consumes and deletes pending heirlooms ONLY for the participating `studentNames`, leaving absent students intact.
    /// Returns exactly what `previewHeirlooms` showed for the same inputs.
    @discardableResult
    public func redeemHeirlooms(className: String?, studentNames: [String], catalog: GameCatalog) throws -> [Int: HeirloomEntry] {
        var data = try load()
        var redeemed: [Int: HeirloomEntry] = [:]
        var seen = Set<String>()
        var changed = false
        for (idx, rawName) in studentNames.enumerated() {
            let name = Self.normalizedStudent(rawName)
            guard !name.isEmpty, seen.insert(name).inserted else { continue }
            guard let i = Self.matchIndex(in: data.pendingHeirlooms, className: className, student: name) else { continue }
            let entry = data.pendingHeirlooms[i]
            data.pendingHeirlooms.remove(at: i)
            data.pendingHeirlooms.removeAll { Self.shadowed($0, className: className, student: name) }
            changed = true
            if Self.isEquipment(entry.itemID, catalog) { redeemed[idx] = entry }
        }
        if changed { try save(data) }
        return redeemed
    }

    /// Creates or replaces a student's pending heirloom entry for `(className, studentName)` without altering
    /// class tower records or any other student's entry.
    /// When `replacingOldEntry` is given (e.g. renaming or reassigning class in an editor), that old slot is removed too.
    @discardableResult
    public func setHeirloom(
        className: String?,
        studentName: String,
        itemID: String,
        sourceFloor: Int = 0,
        catalog: GameCatalog,
        replacingOldEntry oldEntry: HeirloomEntry? = nil,
        at: Date = Date()
    ) throws -> HeirloomEntry {
        let student = Self.normalizedStudent(studentName)
        guard !student.isEmpty else {
            throw GameError("请填写学生姓名。")
        }
        _ = try Self.validatedEquipment(itemID, catalog)
        let cls = Self.normalizedClass(className)
        let floor = max(0, sourceFloor)
        var data = try load()
        if let oldEntry {
            let oldClass = Self.normalizedClass(oldEntry.className)
            let oldStudent = Self.normalizedStudent(oldEntry.studentName)
            data.pendingHeirlooms.removeAll {
                Self.normalizedClass($0.className) == oldClass
                    && Self.normalizedStudent($0.studentName) == oldStudent
            }
        }
        data.pendingHeirlooms.removeAll {
            Self.normalizedClass($0.className) == cls
                && Self.normalizedStudent($0.studentName) == student
        }
        let entry = HeirloomEntry(
            className: cls,
            studentName: student,
            itemID: itemID,
            sourceFloor: floor,
            earnedAt: at
        )
        data.pendingHeirlooms.append(entry)
        try save(data)
        return entry
    }

    /// Removes the pending heirloom entry matching `(className, studentName)`.
    @discardableResult
    public func removeHeirloom(className: String?, studentName: String) throws -> Bool {
        let student = Self.normalizedStudent(studentName)
        guard !student.isEmpty else { return false }
        let cls = Self.normalizedClass(className)
        var data = try load()
        let before = data.pendingHeirlooms.count
        data.pendingHeirlooms.removeAll {
            Self.normalizedClass($0.className) == cls
                && Self.normalizedStudent($0.studentName) == student
        }
        guard data.pendingHeirlooms.count != before else { return false }
        try save(data)
        return true
    }

    /// Removes the saved Trial Tower best floor record for `className` (or the unclassed record when `nil`/empty).
    @discardableResult
    public func removeClassRecord(className: String?) throws -> Bool {
        var data = try load()
        let key = Self.normalizedClassKey(className)
        guard data.recordsByClass.removeValue(forKey: key) != nil else { return false }
        try save(data)
        return true
    }
}
