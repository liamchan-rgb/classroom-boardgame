import Foundation
import ClassroomGameCore

// MARK: - 怪物大乱斗 (electronic "cricket fight")
//
// The teacher gives each student a number 0–500 (points earned, a vote, anything). The number picks the strength tier
// of the monster the student gets (random species inside the tier), then all monsters fight in one round arena until
// one is left. Strength helps but the fight is deliberately swingy: knockback can throw anyone off the edge, the ring
// crumbles inward, items spawn (power, shield, heal, giant, haste, bomb), meteors fall, hits can be dodged or crit.
// The whole fight is simulated up front from a seed (same seed, same fight) and the app plays it back.
// Placing decides the prize tier; the prize inside the tier is random.

public enum BrawlItemKind: String, CaseIterable, Codable {
    case power, shield, heal, giant, haste, bomb
    public var title: String {
        switch self {
        case .power: "力量蘑菇"
        case .shield: "护盾"
        case .heal: "回复药草"
        case .giant: "巨大化"
        case .haste: "疾风"
        case .bomb: "炸弹"
        }
    }
}

public struct BrawlEntry: Equatable, Identifiable, Codable {
    public var id: String
    public var name: String
    /// 0–500.
    public var power: Int
    public var species: String
    public init(id: String, name: String, power: Int, species: String) {
        self.id = id; self.name = name; self.power = MonsterBrawl.clampPower(power); self.species = species
    }
    public var tier: Int { MonsterBrawl.tier(power: power) }
}

public struct MonsterBrawl: Equatable {
    // MARK: Matching

    public static let maxPower = 500
    public static func clampPower(_ p: Int) -> Int { min(maxPower, max(0, p)) }
    /// 0: 0–59, 1: 60–159, 2: 160–269, 3: 270–389, 4: 390–500.
    public static func tier(power: Int) -> Int {
        switch clampPower(power) {
        case ..<60: 0
        case ..<160: 1
        case ..<270: 2
        case ..<390: 3
        default: 4
        }
    }
    public static let tierNames = ["小怪", "游击", "精英", "首领", "传说巨兽"]
    public static let species: [[String]] = [
        ["slime", "acornBandit", "hopShroom", "bubbleCrab"],
        ["wolf", "goblinArcher", "stingWasp", "brambleSprite", "emberLizard", "shadowOwl"],
        ["goblinShaman", "stoneGuardian", "runeKnight", "frostAlphaWolf", "crystalGolem"],
        ["mushroomKing", "caveTroll", "goblinWarlord", "thornTreant"],
        ["ruinDragon", "frostPhoenix", "eclipseBehemoth"],
    ]
    /// A random species of the tier, preferring one nobody else has.
    public static func match(power: Int, avoiding taken: Set<String>, dice: inout MiniGameDice) -> String {
        let pool = species[tier(power: power)]
        let free = pool.filter { !taken.contains($0) }
        let pick = dice.shuffle(free.isEmpty ? pool : free)
        return pick[0]
    }

    // MARK: Fight model

    public struct Fighter: Equatable, Identifiable {
        public let id: String
        public let name: String
        public let power: Int
        public let tier: Int
        public let species: String
        public let maxHP: Double
        public let attack: Double
        public let mass: Double
        /// Body radius in arena units (arena radius 1).
        public let size: Double
        public let speed: Double
        public let dodge: Double
    }
    public enum OutReason: String, Equatable { case knockedOut, ringOut }

    /// One fighter at one moment.
    public struct Snap: Equatable {
        public var x: Double, y: Double
        public var hp: Double
        public var shield: Double
        public var alive: Bool
        /// −1 facing left (the sprites' own facing), +1 right.
        public var facing: Int
        public var power: Bool, giant: Bool, haste: Bool
    }
    public struct Event: Equatable {
        public enum Kind: Equatable {
            case hit(attacker: Int, target: Int, damage: Int, crit: Bool)
            case dodge(attacker: Int, target: Int)
            case knockedOut(Int)
            case ringOut(Int, dx: Double, dy: Double)
            case itemSpawn(item: Int)
            case itemPicked(item: Int, by: Int)
            case bomb(by: Int, x: Double, y: Double)
            case meteorWarning(x: Double, y: Double)
            case meteor(x: Double, y: Double)
            case shrinkStarts
        }
        public var time: Double
        public var kind: Kind
    }
    public struct Item: Equatable, Identifiable {
        public let id: Int
        public let kind: BrawlItemKind
        public let x: Double, y: Double
        public let spawn: Double
        public var gone: Double?
        public var takenBy: Int?
    }

    public static let frameStep = 0.1
    public static let maxDuration = 100.0
    public static let shrinkStart = 14.0
    public static let shrinkEnd = 58.0
    public static let finalRing = 0.30
    public static func ring(at t: Double) -> Double {
        if t <= shrinkStart { return 1 }
        let f = min(1, (t - shrinkStart) / (shrinkEnd - shrinkStart))
        return 1 - (1 - finalRing) * f
    }

    public let fighters: [Fighter]
    /// Every `frameStep` seconds from 0 to `duration`.
    public let frames: [[Snap]]
    public let events: [Event]
    public let items: [Item]
    /// When each fighter left the fight (nil: still standing at the end).
    public let outAt: [Double?]
    public let outReason: [OutReason?]
    /// Fighter indices, 1st place first.
    public let ranking: [Int]
    public let duration: Double

    public func rank(of index: Int) -> Int { (ranking.firstIndex(of: index) ?? ranking.count - 1) + 1 }
    public func frame(at t: Double) -> [Snap] {
        let i = min(frames.count - 1, max(0, Int(t / Self.frameStep)))
        return frames[i]
    }
    /// Positions between two recorded frames, for smooth playback.
    public func interpolated(at t: Double) -> [Snap] {
        let clamped = min(duration, max(0, t))
        let i = min(frames.count - 1, Int(clamped / Self.frameStep))
        guard i + 1 < frames.count else { return frames[i] }
        let f = clamped / Self.frameStep - Double(i)
        return zip(frames[i], frames[i + 1]).map { a, b in
            var s = a
            if b.alive || !a.alive { s.x = a.x + (b.x - a.x) * f; s.y = a.y + (b.y - a.y) * f }
            s.hp = a.hp + (b.hp - a.hp) * f
            return s
        }
    }

    // MARK: Simulation

    private struct Live {
        var x: Double, y: Double, vx: Double = 0, vy: Double = 0
        var hp: Double, shield: Double = 0
        var cooldown: Double
        var alive = true
        var facing = -1
        var powerUntil = -1.0, giantUntil = -1.0, hasteUntil = -1.0
        var target: Int? = nil
        var retarget = 0.0
        var greed: Double
    }

    public init(entries: [BrawlEntry], seed: UInt64) {
        var dice = MiniGameDice(seed: seed)
        func rand() -> Double { Double(dice.next() % 1_000_000) / 1_000_000 }
        func rand(_ a: Double, _ b: Double) -> Double { a + (b - a) * rand() }

        let fighters: [Fighter] = entries.map { e in
            let p = Double(e.power), t = e.tier
            let jitter = { rand(0.9, 1.1) }
            return Fighter(id: e.id, name: e.name, power: e.power, tier: t, species: e.species,
                           maxHP: (110 + p * 0.10) * jitter(), attack: (4.2 + p * 0.0045) * jitter(),
                           mass: 1 + Double(t) * 0.1, size: 0.065 + Double(t) * 0.011,
                           speed: (0.38 - Double(t) * 0.03) * jitter(), dodge: [0.22, 0.17, 0.13, 0.09, 0.06][t])
        }
        let n = fighters.count
        var live: [Live] = []
        let turn = rand(0, 2 * .pi)
        for (i, f) in fighters.enumerated() {
            let a = turn + 2 * .pi * Double(i) / Double(max(1, n))
            live.append(Live(x: cos(a) * 0.62, y: sin(a) * 0.62, hp: f.maxHP, cooldown: rand(0.6, 1.6), greed: rand(0.3, 0.9)))
            live[i].facing = cos(a) > 0 ? -1 : 1
        }
        var events: [Event] = [Event(time: Self.shrinkStart, kind: .shrinkStarts)]
        var items: [Item] = []
        var outAt = [Double?](repeating: nil, count: n), outReason = [OutReason?](repeating: nil, count: n)
        var frames: [[Snap]] = []
        var t = 0.0, nextItem = rand(2.5, 4.5), nextMeteor = rand(7, 10)
        var pendingMeteors: [(x: Double, y: Double, at: Double)] = []
        let dt = 0.05
        var endAt: Double?
        var nextFrame = 0.0

        func snap() -> [Snap] {
            live.map { l in
                Snap(x: l.x, y: l.y, hp: max(0, l.hp), shield: l.shield, alive: l.alive, facing: l.facing,
                     power: l.powerUntil > t, giant: l.giantUntil > t, haste: l.hasteUntil > t)
            }
        }
        func knock(_ i: Int, _ dx: Double, _ dy: Double, _ strength: Double) {
            let len = max(0.0001, (dx * dx + dy * dy).squareRoot())
            let m = live[i].giantUntil > t ? fighters[i].mass * 1.8 : fighters[i].mass
            live[i].vx += dx / len * strength / m
            live[i].vy += dy / len * strength / m
        }
        func eliminate(_ i: Int, _ reason: OutReason) {
            guard live[i].alive else { return }
            live[i].alive = false; outAt[i] = t; outReason[i] = reason
            if reason == .ringOut {
                let len = max(0.0001, (live[i].x * live[i].x + live[i].y * live[i].y).squareRoot())
                events.append(Event(time: t, kind: .ringOut(i, dx: live[i].x / len, dy: live[i].y / len)))
            } else {
                events.append(Event(time: t, kind: .knockedOut(i)))
            }
        }
        func damage(_ i: Int, _ amount: Double) {
            var left = amount
            let absorbed = min(live[i].shield, left)
            live[i].shield -= absorbed; left -= absorbed
            live[i].hp -= left
            if live[i].hp <= 0 { eliminate(i, .knockedOut) }
        }
        func blast(x: Double, y: Double, radius: Double, hurt: ClosedRange<Double>, push: Double, except: Int?) {
            for j in live.indices where live[j].alive && j != except {
                let dx = live[j].x - x, dy = live[j].y - y, d = (dx * dx + dy * dy).squareRoot()
                guard d < radius + fighters[j].size else { continue }
                knock(j, d < 0.01 ? rand(-1, 1) : dx, d < 0.01 ? rand(-1, 1) : dy, push * (1.2 - d / (radius + 0.1)))
                damage(j, rand(hurt.lowerBound, hurt.upperBound))
            }
        }

        while t < Self.maxDuration {
            let ring = Self.ring(at: t)
            // Items.
            if t >= nextItem {
                if items.filter({ $0.gone == nil }).count < 2 {
                    let a = rand(0, 2 * .pi), r = rand(0, 0.7) * ring
                    let kinds = BrawlItemKind.allCases
                    let item = Item(id: items.count, kind: kinds[Int(dice.next() % UInt64(kinds.count))], x: cos(a) * r, y: sin(a) * r, spawn: t)
                    items.append(item)
                    events.append(Event(time: t, kind: .itemSpawn(item: item.id)))
                }
                nextItem = t + rand(3.2, 5.8)
            }
            for k in items.indices where items[k].gone == nil {
                let it = items[k]
                if (it.x * it.x + it.y * it.y).squareRoot() > ring { items[k].gone = t; continue }
                guard let j = live.indices.first(where: { j in
                    live[j].alive && ((live[j].x - it.x) * (live[j].x - it.x) + (live[j].y - it.y) * (live[j].y - it.y)).squareRoot() < fighters[j].size + 0.06
                }) else { continue }
                items[k].gone = t; items[k].takenBy = j
                events.append(Event(time: t, kind: .itemPicked(item: it.id, by: j)))
                switch it.kind {
                case .power: live[j].powerUntil = t + 7
                case .shield: live[j].shield += 22
                case .heal: live[j].hp = min(fighters[j].maxHP, live[j].hp + fighters[j].maxHP * 0.35)
                case .giant: live[j].giantUntil = t + 7
                case .haste: live[j].hasteUntil = t + 7
                case .bomb:
                    events.append(Event(time: t, kind: .bomb(by: j, x: live[j].x, y: live[j].y)))
                    blast(x: live[j].x, y: live[j].y, radius: 0.34, hurt: 8...16, push: 2.2, except: j)
                }
            }
            // Meteors.
            if t >= nextMeteor {
                let a = rand(0, 2 * .pi), r = rand(0, 0.8) * ring
                pendingMeteors.append((cos(a) * r, sin(a) * r, t + 1.3))
                events.append(Event(time: t, kind: .meteorWarning(x: cos(a) * r, y: sin(a) * r)))
                nextMeteor = t + rand(6.5, 10)
            }
            for m in pendingMeteors where m.at <= t {
                events.append(Event(time: t, kind: .meteor(x: m.x, y: m.y)))
                blast(x: m.x, y: m.y, radius: 0.24, hurt: 10...22, push: 2.0, except: nil)
            }
            pendingMeteors.removeAll { $0.at <= t }

            // Think, move, fight.
            let alive = dice.shuffle(live.indices.filter { live[$0].alive })
            for i in alive where live[i].alive {
                let f = fighters[i]
                var gx = 0.0, gy = 0.0
                let d0 = (live[i].x * live[i].x + live[i].y * live[i].y).squareRoot()
                live[i].retarget -= dt
                if live[i].target == nil || live[i].retarget <= 0 || !(live[i].target.map { live[$0].alive } ?? false) {
                    let others = alive.filter { $0 != i && live[$0].alive }
                    if !others.isEmpty {
                        if rand() < 0.3 {
                            live[i].target = others[Int(dice.next() % UInt64(others.count))]
                        } else {
                            live[i].target = others.min { a, b in
                                hypot(live[a].x - live[i].x, live[a].y - live[i].y) < hypot(live[b].x - live[i].x, live[b].y - live[i].y)
                            }
                        }
                    }
                    live[i].retarget = rand(1.5, 3.5)
                }
                let near = items.filter { $0.gone == nil }.min { hypot($0.x - live[i].x, $0.y - live[i].y) < hypot($1.x - live[i].x, $1.y - live[i].y) }
                if d0 > ring * 0.72 {
                    gx = -live[i].x; gy = -live[i].y
                } else if let it = near, hypot(it.x - live[i].x, it.y - live[i].y) < 0.5 * live[i].greed + 0.1 {
                    gx = it.x - live[i].x; gy = it.y - live[i].y
                } else if let tg = live[i].target {
                    gx = live[tg].x - live[i].x; gy = live[tg].y - live[i].y
                }
                let len = max(0.0001, (gx * gx + gy * gy).squareRoot())
                let sp = f.speed * (live[i].hasteUntil > t ? 1.8 : 1)
                let wantX = gx / len * sp, wantY = gy / len * sp
                let blend = min(1, dt * 4.5)
                live[i].vx += (wantX - live[i].vx) * blend
                live[i].vy += (wantY - live[i].vy) * blend
                if abs(live[i].vx) > 0.02 { live[i].facing = live[i].vx > 0 ? 1 : -1 }

                // Attack whoever is in reach (the target first).
                live[i].cooldown -= dt * (live[i].hasteUntil > t ? 1.6 : 1)
                guard live[i].cooldown <= 0 else { continue }
                let reachable = alive.filter { j in
                    j != i && live[j].alive && hypot(live[j].x - live[i].x, live[j].y - live[i].y) < f.size + fighters[j].size + 0.05
                }
                guard let j = reachable.first(where: { $0 == live[i].target }) ?? reachable.first else { continue }
                live[i].cooldown = rand(1.0, 1.6)
                live[i].facing = live[j].x > live[i].x ? 1 : -1
                if rand() < fighters[j].dodge {
                    events.append(Event(time: t, kind: .dodge(attacker: i, target: j)))
                    continue
                }
                let crit = rand() < 0.14
                var dmg = f.attack * rand(0.5, 1.6) * (live[i].powerUntil > t ? 1.6 : 1) * (crit ? 2 : 1)
                if live[i].giantUntil > t { dmg *= 1.25 }
                let push = (0.6 + 1.0 * rand()) * (1 + dmg / 14) * (crit ? 1.7 : 1) * (live[i].giantUntil > t ? 1.5 : 1)
                knock(j, live[j].x - live[i].x, live[j].y - live[i].y, push)
                events.append(Event(time: t, kind: .hit(attacker: i, target: j, damage: Int(dmg.rounded()), crit: crit)))
                damage(j, dmg)
            }
            // Bodies push each other apart.
            for a in alive where live[a].alive {
                for b in alive where b > a && live[b].alive {
                    let dx = live[b].x - live[a].x, dy = live[b].y - live[a].y, d = max(0.0001, (dx * dx + dy * dy).squareRoot())
                    let minD = fighters[a].size + fighters[b].size
                    if d < minD {
                        let o = (minD - d) / 2
                        live[a].x -= dx / d * o; live[a].y -= dy / d * o
                        live[b].x += dx / d * o; live[b].y += dy / d * o
                    }
                }
            }
            for i in live.indices where live[i].alive {
                live[i].x += live[i].vx * dt; live[i].y += live[i].vy * dt
                if (live[i].x * live[i].x + live[i].y * live[i].y).squareRoot() > ring + fighters[i].size * 0.3 { eliminate(i, .ringOut) }
            }
            // Fallen fighters keep their momentum for the fly-off picture.
            for i in live.indices where !live[i].alive && outReason[i] == .ringOut && (outAt[i] ?? 0) > t - 0.8 {
                live[i].x += live[i].vx * dt * 1.6; live[i].y += live[i].vy * dt * 1.6
            }

            if t + 1e-9 >= nextFrame { frames.append(snap()); nextFrame += Self.frameStep }
            t += dt
            if endAt == nil, live.filter(\.alive).count <= 1 { endAt = t + 1.5 }
            if let e = endAt, t >= e { break }
        }
        frames.append(snap())

        // Placing: still standing first (more HP first), then the later someone fell the better.
        let tie = (0..<n).map { _ in dice.next() }
        let order = (0..<n).sorted { a, b in
            switch (outAt[a], outAt[b]) {
            case (nil, nil):
                let ha = live[a].hp / fighters[a].maxHP, hb = live[b].hp / fighters[b].maxHP
                return ha == hb ? tie[a] < tie[b] : ha > hb
            case (nil, _): return true
            case (_, nil): return false
            case let (x?, y?): return x == y ? tie[a] < tie[b] : x > y
            }
        }
        self.fighters = fighters
        self.frames = frames
        self.events = events.sorted { $0.time < $1.time }
        self.items = items
        self.outAt = outAt
        self.outReason = outReason
        self.ranking = order
        self.duration = Double(frames.count - 1) * Self.frameStep
    }

    // MARK: Prizes

    /// Chances (in %) of common / rare / epic / legendary for a placing (1-based) among `count` fighters.
    public static func prizeOdds(rank: Int, count: Int) -> [ItemRarity: Int] {
        if rank == 1 { return [.legendary: 55, .epic: 45] }
        if rank == count { return [.rare: 20, .common: 80] }
        switch rank {
        case 2: return [.legendary: 20, .epic: 60, .rare: 20]
        case 3: return [.epic: 45, .rare: 55]
        default: return [.rare: 45, .common: 55]
        }
    }
    public static func prizeCoins(rank: Int) -> Int { rank >= 1 && rank <= 3 ? [60, 40, 25][rank - 1] : 15 }
    /// A random piece of equipment for each placing (index into `ranking` order), different pieces where possible.
    public static func rollPrizes(ranking: [String], catalog: GameCatalog, dice: inout MiniGameDice) -> [String: String] {
        let pools = TrialLootTable.equipmentPools(catalog: catalog)
        let byRarity: [ItemRarity: [ItemDefinition]] = [.common: pools.common, .rare: pools.rare, .epic: pools.epic, .legendary: pools.legendary]
        var used = Set<String>(), result: [String: String] = [:]
        for (i, id) in ranking.enumerated() {
            let odds = prizeOdds(rank: i + 1, count: ranking.count)
            var roll = dice.roll(100), rarity = ItemRarity.common
            for r in ItemRarity.allCases.reversed() {
                guard let c = odds[r] else { continue }
                if roll <= c { rarity = r; break }
                roll -= c
            }
            let pool = byRarity[rarity] ?? []
            let fresh = pool.filter { !used.contains($0.id) }
            let pick = dice.shuffle((fresh.isEmpty ? pool : fresh).sorted { $0.id < $1.id }).first
            if let pick { used.insert(pick.id); result[id] = pick.id }
        }
        return result
    }
}
