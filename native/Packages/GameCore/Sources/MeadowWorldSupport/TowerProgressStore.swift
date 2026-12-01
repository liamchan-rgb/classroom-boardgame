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

    public func pendingHeirloom(className: String?, studentName: String, catalog: GameCatalog) throws -> HeirloomEntry? {
        let cls = Self.normalizedClass(className)
        let student = Self.normalizedStudent(studentName)
        guard !student.isEmpty else { return nil }
        let data = try load()
        guard let found = data.pendingHeirlooms.first(where: {
            Self.normalizedClass($0.className) == cls && Self.normalizedStudent($0.studentName) == student
        }) else { return nil }
        let item = try catalog.item(found.itemID)
        guard item.kind == .equipment, item.slot != nil else { return nil }
        return found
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
        for pick in picks {
            let item = try catalog.item(pick.itemID)
            guard item.kind == .equipment, item.slot != nil else {
                throw GameError("试炼传承仅限纯装备（\(item.name) 不是装备）。")
            }
        }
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
            data.pendingHeirlooms.removeAll {
                Self.normalizedClass($0.className) == cls && Self.normalizedStudent($0.studentName) == cleanName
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
    public func previewHeirlooms(className: String?, studentNames: [String], catalog: GameCatalog) throws -> [Int: HeirloomEntry] {
        let cls = Self.normalizedClass(className)
        let data = try load()
        var matches: [Int: HeirloomEntry] = [:]
        for (idx, rawName) in studentNames.enumerated() {
            let name = Self.normalizedStudent(rawName)
            guard !name.isEmpty else { continue }
            if let entry = data.pendingHeirlooms.first(where: {
                Self.normalizedClass($0.className) == cls && Self.normalizedStudent($0.studentName) == name
            }),
               let def = try? catalog.item(entry.itemID), def.kind == .equipment, def.slot != nil {
                matches[idx] = entry
            }
        }
        return matches
    }

    /// Consumes and deletes pending heirlooms ONLY for the participating `studentNames`, leaving absent students intact.
    @discardableResult
    public func redeemHeirlooms(className: String?, studentNames: [String], catalog: GameCatalog) throws -> [Int: HeirloomEntry] {
        let cls = Self.normalizedClass(className)
        var data = try load()
        var redeemed: [Int: HeirloomEntry] = [:]
        for (idx, rawName) in studentNames.enumerated() {
            let name = Self.normalizedStudent(rawName)
            guard !name.isEmpty else { continue }
            guard let foundIndex = data.pendingHeirlooms.firstIndex(where: {
                Self.normalizedClass($0.className) == cls && Self.normalizedStudent($0.studentName) == name
            }) else { continue }
            let entry = data.pendingHeirlooms.remove(at: foundIndex)
            if let def = try? catalog.item(entry.itemID), def.kind == .equipment, def.slot != nil {
                redeemed[idx] = entry
            }
        }
        if !redeemed.isEmpty {
            try save(data)
        }
        return redeemed
    }
}
