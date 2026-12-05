import Foundation
import ClassroomGameCore

/// Cleared places come back with new contents (the building stays):
/// - far behind: once the class is `refreshDistanceSteps` steps of road away from a cleared place, it refreshes
///   (one at a time, after an arrival);
/// - a new lesson: opening the trip on a new day refreshes up to `lessonRefreshCount` cleared places.
/// Camps, bosses and places someone stands on never refresh. Each refresh is one undoable operation.
public extension MeadowCampaignSession {
    static let refreshDistanceSteps = 10.0
    static let lessonRefreshCount = 3

    /// Places that are done (fight won, supplies taken, event played), nobody standing there, not a camp or boss.
    func clearedPlaces() -> [MapNode] {
        let s = engine.state
        let occupied = Set(s.players.map(\.nodeID))
        return s.map.nodes.filter { n in
            guard !occupied.contains(n.id) else { return false }
            switch n.kind {
            case .combat: return !s.units.values.contains { $0.kind == .monster && $0.nodeID == n.id && $0.isAlive }
            case .reward: return n.rewardCompleted
            case .empty: return n.siteResolved == true
            case .start, .boss: return false
            }
        }
    }

    /// Road distance (map units) from the nearest of `sources` to every place.
    func roadDistances(from sources: Set<Int>) -> [Int: Double] {
        let layout = snapshot.layout
        var best = [Int: Double]()
        for s in sources { best[s] = 0 }
        var remaining = Set(layout.map.nodes.map(\.id))
        while let node = remaining.min(by: { (best[$0] ?? .infinity, $0) < (best[$1] ?? .infinity, $1) }) {
            remaining.remove(node)
            guard let here = best[node] else { continue }
            for road in layout.roads where road.from == node || road.to == node {
                let other = road.from == node ? road.to : road.from
                let length = zip(road.points, road.points.dropFirst()).reduce(0.0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
                if here + length < (best[other] ?? .infinity) { best[other] = here + length }
            }
        }
        return best
    }

    /// New contents for these places: monsters as hard as the place's distance from camp, a refilled cache, a shop or a
    /// mini-game spot.
    func planRefresh(_ nodes: [Int], dice: inout MiniGameDice) -> [NodeRefresh] {
        let layout = snapshot.layout, catalog = engine.catalog
        let camp = MeadowEncounterPlanner.campDistances(layout).mapValues(\.distance)
        let far = max(1, camp.values.max() ?? 1)
        return nodes.compactMap { id in
            guard let node = engine.state.map.nodes.first(where: { $0.id == id }) else { return nil }
            switch node.kind {
            case .combat:
                let tier = min(3, Int((camp[id] ?? 0) / far * 4))
                let pool = MonsterBrawl.species[tier].filter { (try? catalog.monster($0).boss) == false }
                let usable = pool.isEmpty ? MonsterBrawl.species[0] : pool
                let count = tier >= 2 ? dice.roll(2) : 1 + (dice.roll(3) == 3 ? 1 : 0)
                return NodeRefresh(node: id, monsters: (0..<count).map { _ in usable[dice.roll(usable.count) - 1] })
            case .reward:
                let old = node.reward ?? NodeReward()
                let coins = max(5, old.coins * (70 + dice.roll(50)) / 100)
                var items = [String: Int]()
                if dice.roll(2) == 2 { items["smallPotion"] = 1 }
                return NodeRefresh(node: id, reward: NodeReward(coins: coins, score: old.score, items: items))
            case .empty:
                return NodeRefresh(node: id, site: dice.roll(3) == 1 ? CampaignSiteConfiguration(kind: .shop) : CampaignSiteConfiguration(kind: .arcade))
            case .start, .boss:
                return nil
            }
        }
    }

    private func refreshDice() -> MiniGameDice {
        MiniGameDice(seed: engine.state.map.seed ^ UInt64(engine.history.count &* 7919) ^ 0x5245465245534821)
    }

    /// After an arrival: the cleared place farthest behind the class refreshes once every student is at least
    /// `minSteps` steps of road away from it. Nil when none qualifies.
    @discardableResult func refreshDistantClearedPlace(minSteps: Double = refreshDistanceSteps) throws -> OperationReceipt? {
        guard engine.state.battle == nil, !isCompleted else { return nil }
        let sources = Set(engine.state.players.filter(\.isAlive).map(\.nodeID))
        guard !sources.isEmpty else { return nil }
        let distance = roadDistances(from: sources)
        let limit = minSteps * MeadowMovementRules.distancePerStep
        guard let pick = clearedPlaces().filter({ (distance[$0.id] ?? 0) >= limit })
            .max(by: { (distance[$0.id] ?? 0, -$0.id) < (distance[$1.id] ?? 0, -$1.id) }) else { return nil }
        var dice = refreshDice()
        let plan = planRefresh([pick.id], dice: &dice)
        guard !plan.isEmpty else { return nil }
        return try engine.apply(.refreshNodes(plan, reason: "远离"))
    }

    /// Opening the trip for a lesson: on a new day up to `count` random cleared places refresh. The first time only
    /// records the day. Nil when nothing refreshed.
    @discardableResult func refreshForNewLesson(day: String, count: Int = lessonRefreshCount) throws -> OperationReceipt? {
        guard !isCompleted, engine.state.battle == nil else { return nil }
        let last = snapshot.lessonDay
        guard last != day else { return nil }
        var receipt: OperationReceipt?
        if last != nil {
            var dice = refreshDice()
            let picks = Array(dice.shuffle(clearedPlaces().map(\.id).sorted()).prefix(max(0, count)))
            let plan = planRefresh(picks, dice: &dice)
            if !plan.isEmpty { receipt = try engine.apply(.refreshNodes(plan, reason: "新的一课")) }
        }
        try setLessonDay(day)
        return receipt
    }
}
