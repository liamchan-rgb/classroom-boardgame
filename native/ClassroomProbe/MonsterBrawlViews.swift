import SwiftUI
import UIKit
import ClassroomGameCore
import MeadowWorldSupport
import MeadowBattleSupport

// MARK: - 怪物大乱斗: playback of a pre-simulated arena fight (see MonsterBrawl in GameCore)

@MainActor final class BrawlRun: ObservableObject {
    @Published var entries: [BrawlEntry]
    @Published private(set) var fight: MonsterBrawl?
    @Published private(set) var playing = false
    @Published private(set) var speed: Double = 1
    @Published private(set) var done = false
    /// Student id → prize item id (after the fight).
    @Published private(set) var prizes: [String: String] = [:]
    /// Fight time, refreshed a few times a second for the HUD and the bar (the canvas reads the exact clock).
    @Published private(set) var clock: Double = -3
    static let countdown = 3.0
    let catalog: GameCatalog
    var onDone: (() -> Void)?
    private var base = -3.0
    private var anchor: Date?
    private var timer: Timer?
    private var dice: MiniGameDice
    /// Per fighter: when they struck and when they were struck (for the sprite poses), sorted.
    private(set) var attackTimes: [[Double]] = []
    private(set) var hurtTimes: [[Double]] = []

    init(students: [(id: String, name: String, power: Int)], catalog: GameCatalog, seed: UInt64) {
        self.catalog = catalog
        var d = MiniGameDice(seed: seed ^ 0xB4A1)
        var taken = Set<String>()
        entries = students.map { s in
            let species = MonsterBrawl.match(power: s.power, avoiding: taken, dice: &d)
            taken.insert(species)
            return BrawlEntry(id: s.id, name: s.name, power: s.power, species: species)
        }
        dice = d
    }
    var started: Bool { fight != nil }

    // Setup.
    func setPower(_ id: String, _ value: Int) {
        guard !started, let i = entries.firstIndex(where: { $0.id == id }) else { return }
        let old = entries[i].tier
        entries[i].power = MonsterBrawl.clampPower(value)
        if entries[i].tier != old { rematch(i) }
    }
    private func rematch(_ i: Int) {
        let taken = Set(entries.enumerated().filter { $0.offset != i }.map(\.element.species))
        entries[i].species = MonsterBrawl.match(power: entries[i].power, avoiding: taken, dice: &dice)
    }
    func rerollMonsters() {
        guard !started else { return }
        for i in entries.indices { entries[i].species = "" }
        for i in entries.indices { rematch(i) }
    }
    func fill(_ values: [String: Int]) {
        guard !started else { return }
        for (id, v) in values { setPower(id, v) }
    }
    func randomValues() -> [String: Int] { Dictionary(uniqueKeysWithValues: entries.map { ($0.id, dice.roll(501) - 1) }) }

    // Playback.
    func start() {
        guard !started, entries.count >= 2 else { return }
        let f = MonsterBrawl(entries: entries, seed: dice.next())
        var attacks = Array(repeating: [Double](), count: f.fighters.count), hurts = attacks
        for e in f.events {
            switch e.kind {
            case .hit(let a, let tg, _, _): attacks[a].append(e.time); hurts[tg].append(e.time)
            case .dodge(let a, _): attacks[a].append(e.time)
            default: break
            }
        }
        attackTimes = attacks; hurtTimes = hurts
        MeadowMonsterFrames.retain(Set(entries.map(\.species)))
        fight = f
        base = -Self.countdown; clock = base
        resume()
    }
    func time(_ now: Date) -> Double {
        guard let fight else { return -Self.countdown }
        let t = base + (anchor.map { now.timeIntervalSince($0) * speed } ?? 0)
        return min(fight.duration, t)
    }
    func resume() {
        guard fight != nil, !done, anchor == nil else { return }
        anchor = Date(); playing = true
        timer?.invalidate()
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func pause() {
        guard let a = anchor else { return }
        base += Date().timeIntervalSince(a) * speed
        anchor = nil; playing = false
        timer?.invalidate(); timer = nil
        clock = time(Date())
    }
    func togglePause() { playing ? pause() : resume() }
    func setSpeed(_ s: Double) {
        let now = Date()
        if let a = anchor { base += now.timeIntervalSince(a) * speed; anchor = now }
        speed = s
    }
    func skipToEnd() {
        guard let fight, !done else { return }
        pause(); base = fight.duration; clock = base
        finish()
    }
    private func tick() {
        guard let fight else { return }
        clock = time(Date())
        if clock >= fight.duration { pause(); finish() }
    }
    private func finish() {
        guard let fight, !done else { return }
        let order = fight.ranking.map { fight.fighters[$0].id }
        prizes = MonsterBrawl.rollPrizes(ranking: order, catalog: catalog, dice: &dice)
        done = true
        onDone?()
    }
    func stop() { timer?.invalidate(); timer = nil }

    // Reading the fight.
    var rankingIDs: [String] { fight.map { f in f.ranking.map { f.fighters[$0].id } } ?? [] }
    func aliveCount(at t: Double) -> Int { fight.map { f in f.outAt.filter { $0 == nil || $0! > t }.count } ?? entries.count }
    func placing(of id: String) -> Int? {
        guard let f = fight, let i = f.fighters.firstIndex(where: { $0.id == id }) else { return nil }
        return f.rank(of: i)
    }
    /// Shown placing during the fight: only once out (or at the end).
    func shownPlacing(of id: String, at t: Double) -> Int? {
        guard let f = fight, let i = f.fighters.firstIndex(where: { $0.id == id }) else { return nil }
        if done { return f.rank(of: i) }
        if let o = f.outAt[i], o <= t { return f.rank(of: i) }
        return nil
    }
    /// Live HP ratio for the roster sidebar (1.0 before fight, 0.0 when eliminated).
    func hpRatio(of id: String, at t: Double) -> Double {
        guard let f = fight, let i = f.fighters.firstIndex(where: { $0.id == id }) else { return 1 }
        if let o = f.outAt[i], o <= t { return 0 }
        let snap = f.interpolated(at: max(0, t))[i]
        return max(0, min(1, snap.hp / max(1, f.fighters[i].maxHP)))
    }
    nonisolated static func last(_ list: [Double], before t: Double) -> Double? {
        var lo = 0, hi = list.count
        while lo < hi { let m = (lo + hi) / 2; if list[m] <= t { lo = m + 1 } else { hi = m } }
        return lo > 0 ? list[lo - 1] : nil
    }
}

// MARK: Stage (Pure-Metal 3D Voxel Floating Colosseum + Live 3D Fighters, Meteors, Items & Ring-Out!)

struct BrawlStage: View {
    @ObservedObject var model: MiniGameModel
    @ObservedObject var run: BrawlRun
    let unit: CGFloat
    var isMirror: Bool = false
    var staticOverride: UIImage? = nil

    var body: some View {
        let activePlayback = run.started && run.playing && !run.done
        ZStack {
            TimelineView(.animation(minimumInterval: activePlayback ? (1.0 / 30.0) : (1.0 / 15.0), paused: run.done)) { ctx in
                let t = run.time(ctx.date)
                let wall = ctx.date.timeIntervalSinceReferenceDate
                let snap = painter.with(t: t, wall: wall).buildVoxelSnapshot()
                ZStack {
                    MiniGameVoxelBackdrop(controller: model.voxelController, snapshot: snap, isMirror: isMirror, staticOverride: staticOverride, unit: unit)
                    Canvas { g, _ in
                        painter.with(t: t, wall: wall).paintOverlayOnly(&g)
                    }
                }
            }
            BrawlHUD(model: model, run: run, unit: unit)
        }
        .frame(width: 1280 * unit, height: 720 * unit)
    }
    private var painter: BrawlPainter {
        BrawlPainter(fight: run.fight, entries: run.entries, attackTimes: run.attackTimes, hurtTimes: run.hurtTimes,
                     looks: Dictionary(uniqueKeysWithValues: run.entries.map { e in
                         (e.id, BrawlPainter.Look(name: model.name(e.id), tint: model.studentTint(e.id), monster: MiniGameModel.monsterName(e.species)))
                     }), unit: unit, t: 0, wall: 0)
    }
}

struct BrawlPainter {
    struct Look { let name: String; let tint: Color; let monster: String }
    let fight: MonsterBrawl?
    let entries: [BrawlEntry]
    let attackTimes: [[Double]]
    let hurtTimes: [[Double]]
    let looks: [String: Look]
    let unit: CGFloat
    var t: Double
    var wall: Double
    func with(t: Double, wall: Double) -> BrawlPainter { var c = self; c.t = t; c.wall = wall; return c }

    static let center = CGPoint(x: 640, y: 470)
    static let rx: CGFloat = 450, ry: CGFloat = 196
    private var floatOffsetY: CGFloat {
        // Gentle floating-island hover when intact; subtle seismic tremble during active collapse
        let ring = fight == nil ? 1 : MonsterBrawl.ring(at: max(0, t))
        if ring < 0.999 && ring > MonsterBrawl.finalRing + 0.001 {
            return CGFloat(sin(wall * 1.8) * 1.8 + sin(wall * 29.0) * 0.7) * unit
        }
        return CGFloat(sin(wall * 1.45) * 2.4) * unit
    }
    private func p(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: (Self.center.x + CGFloat(x) * Self.rx) * unit,
                y: (Self.center.y + CGFloat(y) * Self.ry) * unit + floatOffsetY)
    }
    private func ellipse(_ r: CGFloat, dy: CGFloat = 0, grow: CGFloat = 0) -> CGRect {
        CGRect(x: (Self.center.x - Self.rx * r - grow) * unit,
               y: (Self.center.y - Self.ry * r - grow * 0.45 + dy) * unit + floatOffsetY,
               width: (2 * Self.rx * r + 2 * grow) * unit,
               height: (2 * Self.ry * r + grow * 0.9) * unit)
    }
    private static func spriteHeight(tier: Int) -> CGFloat { [86, 102, 118, 136, 156][min(4, max(0, tier))] }
    private static func tierColor(_ tier: Int) -> Color {
        switch tier {
        case 0: Color(red: 0.52, green: 0.62, blue: 0.58)
        case 1: Color(red: 0.24, green: 0.66, blue: 0.44)
        case 2: Color(red: 0.24, green: 0.56, blue: 0.92)
        case 3: Color(red: 0.68, green: 0.34, blue: 0.90)
        default: Color(red: 0.94, green: 0.56, blue: 0.14)
        }
    }

    /// Deterministic impact camera rattle computed from recent high-impact events.
    private func cameraShake(fight: MonsterBrawl, ft: Double) -> CGPoint {
        var trauma: Double = 0
        var k = fight.events.count - 1
        while k >= 0, fight.events[k].time > ft { k -= 1 }
        while k >= 0, fight.events[k].time > ft - 0.55 {
            let e = fight.events[k]; k -= 1
            let age = ft - e.time
            let decay = max(0, 1 - age / 0.42)
            let d2 = decay * decay
            switch e.kind {
            case .meteor: trauma += 1.0 * d2
            case .bomb: trauma += 0.85 * d2
            case .ringOut: trauma += 0.72 * d2
            case .knockedOut: trauma += 0.45 * d2
            case .hit(_, _, _, let crit) where crit: trauma += 0.48 * d2
            case .shrinkStarts: trauma += 0.65 * max(0, 1 - age / 0.55)
            default: break
            }
        }
        let mag = min(1.3, trauma) * 10.5 * Double(unit)
        guard mag > 0.2 else { return .zero }
        let sx = sin(ft * 67.3) * cos(ft * 23.1) * mag
        let sy = cos(ft * 59.7) * sin(ft * 31.4) * mag * 0.78
        return CGPoint(x: sx, y: sy)
    }

    func buildVoxelSnapshot() -> MiniGameVoxelSnapshot {
        let floatZ = Float(sin(wall * 1.45) * 0.25)
        func lp(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: Self.center.x + CGFloat(x) * Self.rx, y: Self.center.y + CGFloat(y) * Self.ry)
        }
        guard let fight else {
            let n = entries.count
            let mons: [MiniGameVoxelMonster] = (0..<n).map { i in
                let e = entries[i]
                let a = -Double.pi / 2 + 2 * .pi * Double(i) / Double(max(1, n))
                return MiniGameVoxelMonster(
                    id: e.id, species: e.species,
                    screenPos: lp(cos(a) * 0.72, sin(a) * 0.72),
                    facing: cos(a) < 0 ? 1 : -1,
                    scale: 0.22 + Float(e.tier) * 0.04,
                    isBoss: false, animPhase: Float(i) * 0.7,
                    targetScreenPos: Self.center
                )
            }
            return MiniGameVoxelSnapshot(preset: .brawlColosseum, monsters: mons, brawlRing: 1.0, brawlFloatZ: floatZ)
        }
        let ft = max(0, t)
        let ring = Float(MonsterBrawl.ring(at: ft))
        let shake = cameraShake(fight: fight, ft: ft)
        let snaps = fight.interpolated(at: ft)
        let prevSnaps = fight.interpolated(at: max(0, ft - 0.08))

        var monsters: [MiniGameVoxelMonster] = []
        var flyingMobs: [VoxelCombatFlyingMobActor] = []
        var effects: [MiniGameVoxelFX] = []
        var craters: [VoxelCombatCraterActor] = []
        var meteors: [MiniGameVoxelMeteor] = []
        var items: [MiniGameVoxelBrawlItem] = []

        for i in fight.fighters.indices {
            let f = fight.fighters[i]
            let s = snaps[i]
            let prev = prevSnaps[i]
            let baseScale: Float = (0.22 + Float(f.tier) * 0.04) * (s.giant ? 1.38 : 1.0)
            if let out = fight.outAt[i], ft >= out {
                let age = ft - out
                if fight.outReason[i] == .knockedOut {
                    if age < 1.1 {
                        monsters.append(MiniGameVoxelMonster(
                            id: f.id, species: f.species, screenPos: lp(s.x, s.y),
                            facing: s.facing >= 0 ? 1 : -1, scale: baseScale,
                            flashWhite: age < 0.16 ? Float(1 - age / 0.16) * 0.8 : 0,
                            dead: false, isBoss: false,
                            actionProgress: 1.5 + Float(min(1, age / 0.85)) * 0.5
                        ))
                    }
                } else if age < 1.25 {
                    let k = Float(age / 1.25)
                    let start = lp(s.x, s.y)
                    let dx: CGFloat = s.x >= 0 ? 280 : -280
                    let end = CGPoint(x: start.x + dx, y: start.y - 120)
                    flyingMobs.append(VoxelCombatFlyingMobActor(
                        id: "ro-\(f.id)", species: f.species, from: start, to: end,
                        progress: k, arcWorldZ: 7.2, spinAngle: Float(age) * 9.0, scale: baseScale * 0.88
                    ))
                }
                continue
            }
            let atkAge = BrawlRun.last(attackTimes[i], before: ft).map { ft - $0 }
            let hurtAge = BrawlRun.last(hurtTimes[i], before: ft).map { ft - $0 }
            let speedMag = Float(hypot(s.x - prev.x, s.y - prev.y))
            let sx: Float = (hurtAge.map { $0 >= 0 && $0 < 0.24 ? 1.0 + Float(sin($0 / 0.24 * .pi)) * 0.18 : 1.0 }) ?? 1.0
            let sy: Float = (hurtAge.map { $0 >= 0 && $0 < 0.24 ? 1.0 - Float(sin($0 / 0.24 * .pi)) * 0.14 : 1.0 }) ?? 1.0
            let act: Float = {
                if let hu = hurtAge, hu >= 0 && hu < 0.28 { return -Float(1 - hu / 0.28) * 0.78 }
                if let a = atkAge, a >= 0 && a < 0.34 { return Float(a / 0.34) }
                return 0
            }()
            let aura = s.giant ? 1 : (s.power ? 2 : (s.haste ? 3 : 0))
            let myPt = lp(s.x, s.y)
            let nearestRivalPt: CGPoint? = fight.fighters.indices
                .filter { j in
                    j != i && (fight.outAt[j].map { ft < $0 } ?? true)
                }
                .min { a, b in
                    hypot(snaps[a].x - s.x, snaps[a].y - s.y) < hypot(snaps[b].x - s.x, snaps[b].y - s.y)
                }
                .map { lp(snaps[$0].x, snaps[$0].y) }
            monsters.append(MiniGameVoxelMonster(
                id: f.id, species: f.species, screenPos: myPt,
                facing: s.facing >= 0 ? 1 : -1, scale: baseScale,
                squashX: sx, squashY: sy,
                flashWhite: (hurtAge.map { $0 >= 0 && $0 < 0.15 ? Float(1 - $0 / 0.15) * 0.85 : 0 }) ?? 0,
                dead: false, isBoss: false, shieldActive: s.shield > 0.5, shieldScale: baseScale * 0.96,
                moveIntensity: min(1.0, speedMag * 18.0), actionProgress: act, animPhase: Float(i) * 0.7, auraKind: aura,
                targetScreenPos: nearestRivalPt
            ))
        }

        for it in fight.items where it.spawn <= ft && (it.gone ?? .infinity) > ft {
            let age = ft - it.spawn
            let u = min(1, age / 0.32)
            let pop = Float(u < 1 ? (1 + 2.4 * pow(u - 1, 3) + 1.4 * pow(u - 1, 2)) : 1.0)
            let kStr: String = {
                switch it.kind {
                case .power: return "power"
                case .shield: return "shield"
                case .heal: return "heal"
                case .giant: return "giant"
                case .haste: return "haste"
                case .bomb: return "bomb"
                }
            }()
            let tint: SIMD3<Float> = {
                switch it.kind {
                case .power: return SIMD3(1, 0.42, 0.20)
                case .shield: return SIMD3(0.35, 0.85, 1.0)
                case .heal: return SIMD3(0.35, 0.96, 0.55)
                case .giant: return SIMD3(0.82, 0.48, 1.0)
                case .haste: return SIMD3(0.35, 0.95, 1.0)
                case .bomb: return SIMD3(1, 0.65, 0.18)
                }
            }()
            items.append(MiniGameVoxelBrawlItem(
                id: "it-\(it.id)", kind: kStr, screenPos: lp(it.x, it.y),
                popScale: max(0.2, pop), bobOffset: Float(sin(wall * 4.2 + Double(it.id))) * 0.45, tint: tint
            ))
        }

        for e in fight.events where e.time <= ft {
            let age = ft - e.time
            switch e.kind {
            case let .meteorWarning(x, y) where age < 1.35:
                let k = Float(min(1, max(0, age / 1.3)))
                effects.append(MiniGameVoxelFX(id: "mw-\(e.time)", style: .dangerZone(fillProgress: k), screenPos: lp(x, y), worldZ: 0.2, progress: k, tint: SIMD3(1, 0.3, 0.15), scale: 1.55))
                if k > 0.45 {
                    meteors.append(MiniGameVoxelMeteor(id: "mt-\(e.time)", targetScreenPos: lp(x, y), fallProgress: (k - 0.45) / 0.55))
                }
            case let .meteor(x, y) where age < 12.0:
                let fade = age < 8.5 ? 1.0 : max(0, 1.0 - (age - 8.5) / 3.5)
                craters.append(VoxelCombatCraterActor(id: "mc-\(e.time)", screenPos: lp(x, y), scale: 1.25, alpha: Float(fade * 0.9), tint: SIMD3(1, 0.46, 0.14)))
                if age < 0.72 {
                    let k = Float(age / 0.72)
                    effects.append(MiniGameVoxelFX(id: "me-\(e.time)", style: .shockRing, screenPos: lp(x, y), worldZ: 0.2, progress: k, tint: SIMD3(1, 0.56, 0.16), scale: 1.9))
                    effects.append(MiniGameVoxelFX(id: "ms-\(e.time)", style: .burstSparks, screenPos: lp(x, y), worldZ: 1.6, progress: k, tint: SIMD3(1, 0.72, 0.22), scale: 1.7))
                }
            case let .bomb(_, x, y) where age < 10.0:
                let fade = age < 7.0 ? 1.0 : max(0, 1.0 - (age - 7.0) / 3.0)
                craters.append(VoxelCombatCraterActor(id: "bc-\(e.time)", screenPos: lp(x, y), scale: 0.95, alpha: Float(fade * 0.85), tint: SIMD3(1, 0.52, 0.18)))
                if age < 0.58 {
                    let k = Float(age / 0.58)
                    effects.append(MiniGameVoxelFX(id: "be-\(e.time)", style: .shockRing, screenPos: lp(x, y), worldZ: 0.2, progress: k, tint: SIMD3(1, 0.70, 0.22), scale: 1.6))
                    effects.append(MiniGameVoxelFX(id: "bs-\(e.time)", style: .burstSparks, screenPos: lp(x, y), worldZ: 1.4, progress: k, tint: SIMD3(1, 0.76, 0.28), scale: 1.45))
                }
            case let .hit(_, tg, _, crit) where age < 0.36:
                let k = Float(age / 0.36)
                effects.append(MiniGameVoxelFX(id: "ht-\(e.time)-\(tg)", style: .burstSparks, screenPos: lp(snaps[tg].x, snaps[tg].y), worldZ: 2.0, progress: k, tint: crit ? SIMD3(1, 0.88, 0.28) : SIMD3(1, 0.96, 0.88), scale: crit ? 1.4 : 0.95))
            case let .ringOut(i, dx, dy) where age < 0.72:
                let pt = fight.frame(at: e.time)[i]
                effects.append(MiniGameVoxelFX(id: "ro-\(e.time)-\(i)", style: .ringOutBeam(angle: Float(atan2(-dy, -dx))), screenPos: lp(pt.x, pt.y), worldZ: 1.4, progress: Float(age / 0.72), tint: SIMD3(1, 0.72, 0.22), scale: 1.25))
            default: break
            }
        }

        if craters.count > 6 { craters = Array(craters.suffix(6)) }
        if effects.count > 18 { effects = Array(effects.suffix(18)) }
        return MiniGameVoxelSnapshot(
            preset: .brawlColosseum, monsters: monsters, effects: effects,
            craters: craters, flyingMobs: flyingMobs, brawlItems: items, brawlMeteors: meteors,
            brawlRing: ring, brawlFloatZ: floatZ,
            cameraShake: CGPoint(x: shake.x / max(0.01, unit), y: shake.y / max(0.01, unit))
        )
    }

    func paintOverlayOnly(_ g: inout GraphicsContext) {
        guard let fight else {
            let n = entries.count
            for i in 0..<n {
                let e = entries[i]
                let a = -Double.pi / 2 + 2 * .pi * Double(i) / Double(max(1, n))
                let foot = p(cos(a) * 0.72, sin(a) * 0.72)
                let h = Self.spriteHeight(tier: e.tier) * unit
                let look = looks[e.id]
                label(&g, "\(look?.name ?? e.name) · \(e.power)", at: CGPoint(x: foot.x, y: foot.y - h * 0.96), tint: look?.tint ?? .gray, size: 15)
                label(&g, "\(MonsterBrawl.tierNames[e.tier]) · \(look?.monster ?? "")", at: CGPoint(x: foot.x, y: foot.y + 18 * unit), tint: Self.tierColor(e.tier).opacity(0.92), size: 12)
            }
            return
        }
        let ft = max(0, t)
        let snaps = fight.interpolated(at: ft)
        for i in fight.fighters.indices where snaps[i].alive || (fight.outAt[i].map { ft - $0 < 0.35 } ?? false) {
            drawTag(&g, fight, i, snaps[i], ft)
        }
        var k = fight.events.count - 1
        while k >= 0, fight.events[k].time > ft { k -= 1 }
        while k >= 0, fight.events[k].time > ft - 1.5 {
            let e = fight.events[k]; k -= 1
            let age = ft - e.time
            switch e.kind {
            case let .hit(_, tg, dmg, crit) where age < 0.95:
                let pt = p(snaps[tg].x, snaps[tg].y)
                floating(&g, crit ? "暴击 -\(dmg)!" : "-\(dmg)", at: CGPoint(x: pt.x, y: pt.y - 78 * unit), age: age, color: crit ? MiniGamePalette.goldBright : .white, size: crit ? 32 : 22)
            case let .dodge(_, tg) where age < 0.95:
                let pt = p(snaps[tg].x, snaps[tg].y)
                floating(&g, "闪避!", at: CGPoint(x: pt.x, y: pt.y - 78 * unit), age: age / 0.95, color: Color(red: 0.62, green: 0.96, blue: 1.0), size: 21)
            case let .itemPicked(item, by) where age < 1.2:
                let pt = p(snaps[by].x, snaps[by].y)
                floating(&g, fight.items[item].kind.title + "!", at: CGPoint(x: pt.x, y: pt.y - 94 * unit), age: age / 1.2, color: Self.itemLook(fight.items[item].kind).glow, size: 25)
            case let .ringOut(i, _, _) where age < 1.4:
                let at = p(fight.frame(at: e.time)[i].x, fight.frame(at: e.time)[i].y)
                floating(&g, "出界！", at: CGPoint(x: at.x, y: at.y - 92 * unit), age: age / 1.4, color: Color(red: 1.0, green: 0.62, blue: 0.16), size: 40)
            case let .knockedOut(i) where age < 1.4:
                let at = p(snaps[i].x, snaps[i].y)
                floating(&g, "倒下！", at: CGPoint(x: at.x, y: at.y - 92 * unit), age: age / 1.4, color: Color(red: 1.0, green: 0.34, blue: 0.30), size: 36)
            default: break
            }
        }
    }

    private func drawTag(_ g: inout GraphicsContext, _ fight: MonsterBrawl, _ i: Int, _ s: MonsterBrawl.Snap, _ ft: Double) {
        let f = fight.fighters[i]
        let h = Self.spriteHeight(tier: f.tier) * unit * (s.giant ? 1.44 : 1)
        let foot = p(s.x, s.y)
        let look = looks[f.id]
        let top = max(68 * unit, foot.y - h * 0.98)
        var buffs = ""
        if s.power { buffs += "🔥" }
        if s.giant { buffs += "👑" }
        if s.haste { buffs += "💨" }
        label(&g, (look?.name ?? f.name) + buffs, at: CGPoint(x: foot.x, y: top), tint: look?.tint ?? .gray, size: 14)

        let w = 72 * unit, bh = 8 * unit
        let bar = CGRect(x: foot.x - w / 2, y: top + 12 * unit, width: w, height: bh)
        g.fill(Path(roundedRect: bar, cornerRadius: bh / 2), with: .color(MiniGamePalette.battlePlate.opacity(0.85)))
        let ratio = max(0, min(1, s.hp / f.maxHP))
        let col = ratio > 0.5 ? Color(red: 0.30, green: 0.88, blue: 0.42)
            : ratio > 0.25 ? Color(red: 1.0, green: 0.78, blue: 0.22)
            : Color(red: 1.0, green: 0.30, blue: 0.26)
        g.fill(Path(roundedRect: CGRect(x: bar.minX + 1.2 * unit, y: bar.minY + 1.2 * unit, width: max(0, (w - 2.4 * unit) * ratio), height: bh - 2.4 * unit), cornerRadius: bh / 2), with: .color(col))
        g.stroke(Path(roundedRect: bar, cornerRadius: bh / 2), with: .color(MiniGamePalette.battleRim.opacity(0.75)), lineWidth: 1.1 * unit)
        if s.shield > 0.5 {
            let sw = min(w - 2 * unit, (w - 2 * unit) * s.shield / f.maxHP)
            g.fill(Path(roundedRect: CGRect(x: bar.minX + unit, y: bar.maxY + 2 * unit, width: sw, height: 3.5 * unit), cornerRadius: 1.8 * unit),
                   with: .color(Color(red: 0.42, green: 0.84, blue: 1.0)))
        }
    }

    private func label(_ g: inout GraphicsContext, _ text: String, at center: CGPoint, tint: Color, size: CGFloat) {
        let resolved = g.resolve(Text(text).font(.system(size: size * unit, weight: .heavy, design: .rounded)).foregroundColor(.white))
        let sz = resolved.measure(in: CGSize(width: 400 * unit, height: 60 * unit))
        let box = CGRect(x: center.x - sz.width / 2 - 8 * unit, y: center.y - sz.height / 2 - 2.5 * unit, width: sz.width + 16 * unit, height: sz.height + 5 * unit)
        g.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(tint.opacity(0.92)))
        g.stroke(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(MiniGamePalette.battleRim.opacity(0.9)), lineWidth: 1.3 * unit)
        g.draw(resolved, at: center)
    }

    // MARK: Bespoke HD-2D Power-Up Items

    private static func itemLook(_ k: BrawlItemKind) -> (symbol: String, color: Color, glow: Color) {
        switch k {
        case .power:  ("flame.fill", Color(red: 0.96, green: 0.30, blue: 0.22), Color(red: 1.0, green: 0.62, blue: 0.20))
        case .shield: ("shield.fill", Color(red: 0.22, green: 0.62, blue: 0.98), Color(red: 0.54, green: 0.90, blue: 1.0))
        case .heal:   ("cross.fill", Color(red: 0.24, green: 0.82, blue: 0.42), Color(red: 0.62, green: 1.0, blue: 0.68))
        case .giant:  ("crown.fill", Color(red: 0.68, green: 0.36, blue: 0.96), Color(red: 1.0, green: 0.84, blue: 0.38))
        case .haste:  ("wind", Color(red: 0.18, green: 0.82, blue: 0.92), Color(red: 0.68, green: 0.98, blue: 1.0))
        case .bomb:   ("burst.fill", Color(red: 0.94, green: 0.48, blue: 0.16), Color(red: 1.0, green: 0.80, blue: 0.28))
        }
    }

    private func floating(_ g: inout GraphicsContext, _ text: String, at c: CGPoint, age: Double, color: Color, size: CGFloat) {
        let k = min(1, max(0, age))
        let popScale: CGFloat = age < 0.14 ? CGFloat(0.65 + (age / 0.14) * 0.50) : (age < 0.24 ? CGFloat(1.15 - ((age - 0.14) / 0.10) * 0.15) : 1.0)
        let font = Font.system(size: size * unit * popScale, weight: .black, design: .rounded)
        let resolved = g.resolve(Text(text).font(font).foregroundColor(color))
        let shade = g.resolve(Text(text).font(font).foregroundColor(.black.opacity(0.75)))
        let pos = CGPoint(x: c.x, y: c.y - CGFloat(k) * 52 * unit)
        var c2 = g
        c2.opacity = 1 - max(0, k - 0.62) / 0.38
        for ox in [-1.8, 1.8] as [CGFloat] {
            for oy in [-1.8, 1.8] as [CGFloat] {
                c2.draw(shade, at: CGPoint(x: pos.x + ox * unit, y: pos.y + oy * unit))
            }
        }
        c2.draw(resolved, at: pos)
    }

    /// Super-Smash-Bros style diagonal energy KO blast beam erupting when a monster gets thrown off the floating island!
}

// MARK: HUD (HD-2D RPG Roster Ledger, Fighting Countdown & Trophy Podium Results)

private struct BrawlHUD: View {
    @ObservedObject var model: MiniGameModel
    @ObservedObject var run: BrawlRun
    let unit: CGFloat
    var body: some View {
        ZStack {
            roster.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.top, 70 * unit).padding(.trailing, 18 * unit)
            if run.started, !run.done, run.clock < 0.7 { countdown }
            if run.started, !run.done, run.clock > MonsterBrawl.shrinkStart - 2.5, run.clock < MonsterBrawl.shrinkStart + 1.8 {
                pill("🌋 浮岛开始崩塌！", color: Color(red: 0.88, green: 0.24, blue: 0.10))
                    .frame(maxHeight: .infinity, alignment: .top).padding(.top, 76 * unit)
            }
            if run.done { results }
        }
        .allowsHitTesting(false)
    }

    private var countdown: some View {
        let n = Int(ceil(-run.clock))
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(red: 1.0, green: 0.62, blue: 0.14).opacity(0.42), .clear], center: .center, startRadius: 10 * unit, endRadius: 135 * unit))
                .frame(width: 270 * unit, height: 270 * unit)
            Text(n > 0 ? "\(n)" : "开战！")
                .font(.system(size: (n > 0 ? 132 : 108) * unit, weight: .black, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [.white, MiniGamePalette.goldBright, Color(red: 0.96, green: 0.54, blue: 0.12)], startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(red: 0.22, green: 0.08, blue: 0.02).opacity(0.85), radius: 6 * unit, y: 5 * unit)
                .shadow(color: Color.orange.opacity(0.55), radius: 18 * unit)
        }
        .id(n).transition(.scale(scale: 1.45).combined(with: .opacity))
        .animation(.spring(response: 0.28, dampingFraction: 0.58), value: n)
    }

    private func pill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 24 * unit, weight: .black, design: .rounded)).foregroundStyle(.white)
            .padding(.horizontal, 22 * unit).padding(.vertical, 8 * unit)
            .background(Capsule().fill(LinearGradient(colors: [color, color.opacity(0.82)], startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().stroke(MiniGamePalette.goldBright, lineWidth: 2 * unit))
            .shadow(color: .black.opacity(0.45), radius: 10 * unit, y: 4 * unit)
    }

    private var roster: some View {
        VStack(alignment: .leading, spacing: 6 * unit) {
            if run.started {
                HStack(spacing: 6 * unit) {
                    Image(systemName: "flame.fill").font(.system(size: 13 * unit, weight: .black)).foregroundStyle(MiniGamePalette.goldBright)
                    Text(run.done ? "最终排名" : "存活 \(run.aliveCount(at: run.clock))/\(run.entries.count)")
                        .font(.system(size: 16 * unit, weight: .black, design: .rounded)).foregroundStyle(MiniGamePalette.battleRim)
                }
            }
            ForEach(run.entries) { e in
                let placing = run.shownPlacing(of: e.id, at: run.clock)
                let hp = run.hpRatio(of: e.id, at: run.clock)
                HStack(spacing: 7 * unit) {
                    MiniGameFace(student: model.student(e.id), size: 28 * unit, tint: model.studentTint(e.id))
                    VStack(alignment: .leading, spacing: 2 * unit) {
                        Text(model.name(e.id))
                            .font(.system(size: 13.5 * unit, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("\(MiniGameModel.monsterName(e.species)) · \(e.power)")
                            .font(.system(size: 10.5 * unit, weight: .bold, design: .rounded))
                            .foregroundStyle(MiniGamePalette.battleRim.opacity(0.78))
                            .lineLimit(1)
                        if run.started {
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.black.opacity(0.5))
                                    Capsule().fill(hp > 0.5 ? Color(red: 0.34, green: 0.88, blue: 0.44) : hp > 0.25 ? Color.yellow : Color(red: 1, green: 0.34, blue: 0.28))
                                        .frame(width: g.size.width * CGFloat(hp))
                                }
                            }
                            .frame(height: 4 * unit)
                        }
                    }
                    Spacer(minLength: 4 * unit)
                    if let placing {
                        Text("第\(placing)")
                            .font(.system(size: 13.5 * unit, weight: .black, design: .rounded))
                            .foregroundStyle(placing == 1 ? MiniGamePalette.goldBright : MiniGamePalette.battleRim.opacity(0.72))
                    }
                }
                .opacity(placing != nil && !run.done ? 0.45 : 1)
            }
        }
        .frame(width: 214 * unit)
        .padding(11 * unit)
        .background(
            RoundedRectangle(cornerRadius: 15 * unit, style: .continuous)
                .fill(LinearGradient(colors: [MiniGamePalette.woodTop.opacity(0.88), MiniGamePalette.battlePlate.opacity(0.90)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15 * unit, style: .continuous)
                .stroke(MiniGamePalette.goldStroke, lineWidth: 1.8 * unit)
        )
        .shadow(color: .black.opacity(0.42), radius: 10 * unit, y: 4 * unit)
        .opacity(run.done ? 0 : 1)
    }

    private var results: some View {
        let ids = run.rankingIDs
        return VStack(spacing: 10 * unit) {
            HStack(spacing: 10 * unit) {
                if let crown = VoxelSpriteBaker.shared.uiIconImage(kind: .crown) {
                    Image(uiImage: crown).resizable().interpolation(.high).scaledToFit().frame(width: 44 * unit, height: 34 * unit)
                }
                Text("怪物大乱斗 · 战果榜")
                    .font(.system(size: 32 * unit, weight: .black, design: .rounded))
                    .foregroundStyle(MiniGamePalette.ink)
            }
            ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                let e = run.entries.first { $0.id == id }
                let item = run.prizes[id]
                let def = item.flatMap { try? run.catalog.item($0) }
                let rarity = item.map { ItemRarity.of($0, item: def) } ?? .common
                HStack(spacing: 10 * unit) {
                    Text(["🥇", "🥈", "🥉"].indices.contains(i) ? ["🥇", "🥈", "🥉"][i] : "\(i + 1)")
                        .font(.system(size: (i < 3 ? 28 : 20) * unit, weight: .black, design: .rounded)).frame(width: 40 * unit)
                    MiniGameFace(student: model.student(id), size: 38 * unit, tint: model.studentTint(id))
                    VStack(alignment: .leading, spacing: 1 * unit) {
                        Text(model.name(id)).font(.system(size: 18 * unit, weight: .heavy, design: .rounded))
                        Text(e.map { MiniGameModel.monsterName($0.species) } ?? "").font(.system(size: 12 * unit, weight: .bold, design: .rounded)).opacity(0.68)
                    }.frame(width: 142 * unit, alignment: .leading)
                    if let item {
                        Image(uiImage: MeadowItemIcon.image(item, item: def)).resizable().interpolation(.high).frame(width: 38 * unit, height: 38 * unit)
                        Text(def?.name ?? item).font(.system(size: 16 * unit, weight: .heavy, design: .rounded)).foregroundStyle(Color(uiColor: rarity.inkColor))
                    }
                    Spacer(minLength: 0)
                    Text("+\(MonsterBrawl.prizeCoins(rank: i + 1)) 金币")
                        .font(.system(size: 14.5 * unit, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.goldDeep)
                }
                .foregroundStyle(MiniGamePalette.ink)
                .padding(.horizontal, 12 * unit).padding(.vertical, 6 * unit)
                .background(RoundedRectangle(cornerRadius: 12 * unit, style: .continuous).fill(Color(uiColor: rarity.surfaceTint).opacity(0.92)))
                .overlay(RoundedRectangle(cornerRadius: 12 * unit, style: .continuous).stroke(i == 0 ? MiniGamePalette.gold : Color(uiColor: rarity.badgeColor).opacity(0.75), lineWidth: (i == 0 ? 2.4 : 1.5) * unit))
            }
        }
        .frame(width: 620 * unit)
        .padding(22 * unit)
        .background(
            RoundedRectangle(cornerRadius: 24 * unit, style: .continuous)
                .fill(LinearGradient(colors: [MiniGamePalette.parchmentTop, MiniGamePalette.parchmentBottom], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24 * unit, style: .continuous)
                .stroke(MiniGamePalette.goldStroke, lineWidth: 3 * unit)
        )
        .shadow(color: .black.opacity(0.45), radius: 22 * unit, y: 10 * unit)
        .transition(.scale.combined(with: .opacity))
    }
}

// MARK: Teacher's bar

struct BrawlBarControls: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var model: MiniGameModel
    @ObservedObject var run: BrawlRun
    var body: some View {
        if !run.started {
            Menu {
                Button { run.fill(Dictionary(uniqueKeysWithValues: run.entries.map { ($0.id, game.campaign?.engine.state.units[$0.id]?.score ?? 0) })) } label: { Label("按积分填", systemImage: "star") }
                Button { run.fill(Dictionary(uniqueKeysWithValues: run.entries.map { ($0.id, game.campaign?.engine.state.units[$0.id]?.coins ?? 0) })) } label: { Label("按金币填", systemImage: "bitcoinsign.circle") }
                Button { run.fill(run.randomValues()) } label: { Label("全部随机", systemImage: "dice") }
                Button { run.fill(Dictionary(uniqueKeysWithValues: run.entries.map { ($0.id, 0) })) } label: { Label("全部清零", systemImage: "0.circle") }
            } label: { Label("填数值", systemImage: "number") }
                .buttonStyle(GlassIconButtonStyle()).menuStyle(.button)
            Button { run.rerollMonsters() } label: { Label("重新匹配", systemImage: "shuffle") }.buttonStyle(GlassIconButtonStyle())
            Button { run.start() } label: { Label("开战", systemImage: "burst.fill") }
                .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true)).disabled(run.entries.count < 2)
        } else if !run.done {
            Button { run.togglePause() } label: { Label(run.playing ? "暂停" : "继续", systemImage: run.playing ? "pause.fill" : "play.fill") }
                .buttonStyle(GlassIconButtonStyle(prominent: true))
            Menu {
                ForEach([0.5, 1, 2, 3], id: \.self) { s in
                    Button { run.setSpeed(s) } label: { Label("\(s == 0.5 ? "0.5" : String(Int(s)))×", systemImage: run.speed == s ? "checkmark" : "speedometer") }
                }
            } label: { Label("\(run.speed == 0.5 ? "0.5" : String(Int(run.speed)))×", systemImage: "speedometer") }
                .buttonStyle(GlassIconButtonStyle()).menuStyle(.button)
            Button { run.skipToEnd() } label: { Label("跳到结果", systemImage: "forward.end.fill") }.buttonStyle(GlassIconButtonStyle(tint: .orange))
        }
    }
}

/// Second bar row before the fight: each student's 0–500 value.
struct BrawlPowerRow: View {
    @ObservedObject var model: MiniGameModel
    @ObservedObject var run: BrawlRun
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(run.entries) { e in
                    HStack(spacing: 5) {
                        MiniGameFace(student: model.student(e.id), size: 24, tint: model.studentTint(e.id))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(model.name(e.id)).font(.caption.bold()).lineLimit(1)
                            Text("\(MonsterBrawl.tierNames[e.tier]) · \(MiniGameModel.monsterName(e.species))").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        TextField("0–500", text: Binding(
                            get: { String(e.power) },
                            set: { text in
                                let half = text.map { c -> Character in
                                    guard let v = c.unicodeScalars.first?.value, v >= 0xFF10, v <= 0xFF19 else { return c }
                                    return Character(UnicodeScalar(v - 0xFF10 + 48)!)
                                }
                                run.setPower(e.id, Int(String(half.filter(\.isNumber)).prefix(4)) ?? 0)
                            }))
                            .textFieldStyle(.roundedBorder).frame(width: 58).multilineTextAlignment(.center)
                            .keyboardType(.numberPad)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.5)))
                }
            }
        }
    }
}

/// The bar's status line for the brawl.
struct BrawlStatus: View {
    @ObservedObject var run: BrawlRun
    var body: some View {
        if !run.started {
            Text("\(run.entries.count) 名学生 · 填好 0–500 数值后开战")
        } else if run.done {
            Text("冠军：\(run.rankingIDs.first.flatMap { id in run.entries.first { $0.id == id }?.name } ?? "")")
        } else {
            Text(run.clock < 0 ? "倒计时…" : "存活 \(run.aliveCount(at: run.clock))/\(run.entries.count) · 第 \(Int(run.clock)) 秒")
        }
    }
}
