import Foundation
import ClassroomGameCore

/// Lightweight metadata summary for listing saved Auto-Chess sessions.
public struct AutoChessSaveSummary: Codable, Equatable, Identifiable {
    public var id: UUID
    public var className: String?
    public var mode: AutoChessMode
    public var currentStage: Int
    public var totalStages: Int
    public var totalScore: Int
    public var targetScore: Int
    public var studentNames: [String]
    public var updatedAt: Date

    public init(state: AutoChessState) {
        self.id = state.id
        self.className = state.config.className
        self.mode = state.config.mode
        self.currentStage = state.currentStage
        self.totalStages = state.config.totalStages
        self.totalScore = state.heroes.reduce(0) { $0 + $1.personalScore }
        self.targetScore = state.config.targetScore
        self.studentNames = state.heroes.map(\.name)
        self.updatedAt = state.updatedAt
    }
}

/// Isolated persistence store for Auto-Chess mode (`~/Library/Application Support/ClassroomMeadow/auto-chess/`).
/// Never reads or modifies `MeadowCampaignSave` or legacy campaign slots.
public struct AutoChessSaveStore {
    public let directory: URL

    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClassroomMeadow/auto-chess", isDirectory: true)
    }

    public init(directory: URL = AutoChessSaveStore.defaultDirectory) {
        self.directory = directory
    }

    private func fileURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        JSONDecoder()
    }

    public func save(_ state: AutoChessState) throws {
        guard state.formatVersion == AutoChessState.currentFormatVersion else {
            throw GameError("不支持的自走棋存档版本：\(state.formatVersion)")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try makeEncoder().encode(state)
        try data.write(to: fileURL(for: state.id), options: .atomic)
    }

    public func load(id: UUID) throws -> AutoChessState {
        let url = fileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw GameError("找不到自走棋存档：\(id.uuidString)")
        }
        let data = try Data(contentsOf: url)
        let state = try makeDecoder().decode(AutoChessState.self, from: data)
        guard state.formatVersion == AutoChessState.currentFormatVersion else {
            throw GameError("自走棋存档版本不兼容：\(state.formatVersion)")
        }
        return state
    }

    public func list() throws -> [AutoChessSaveSummary] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ).filter { $0.pathExtension.lowercased() == "json" }

        let decoder = makeDecoder()
        var summaries: [AutoChessSaveSummary] = []
        for url in urls {
            guard let data = try? Data(contentsOf: url),
                  let state = try? decoder.decode(AutoChessState.self, from: data),
                  state.formatVersion == AutoChessState.currentFormatVersion else {
                continue
            }
            summaries.append(AutoChessSaveSummary(state: state))
        }
        return summaries.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func latest() throws -> AutoChessState? {
        guard let newest = try list().first else { return nil }
        return try load(id: newest.id)
    }

    public func delete(id: UUID) throws {
        let url = fileURL(for: id)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
