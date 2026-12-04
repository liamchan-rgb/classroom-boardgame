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

// MARK: Cached HD-2D Brawl Art Assets

private enum BrawlArt {
    static let platform: UIImage? = UIImage(named: "MiniGameBrawlPlatform")
    static let meteor: UIImage? = UIImage(named: "MiniGameBrawlMeteor")
    static let crater: UIImage? = UIImage(named: "MiniGameBrawlCrater")
    static let crown: UIImage? = UIImage(named: "MiniGameCrown")
    static let items: [BrawlItemKind: UIImage] = {
        var out: [BrawlItemKind: UIImage] = [:]
        let names: [BrawlItemKind: String] = [
            .power: "MiniGameBrawlItemPower",
            .shield: "MiniGameBrawlItemShield",
            .heal: "MiniGameBrawlItemHeal",
            .giant: "MiniGameBrawlItemGiant",
            .haste: "MiniGameBrawlItemHaste",
            .bomb: "MiniGameBrawlItemBomb",
        ]
        for (k, n) in names { if let img = UIImage(named: n) { out[k] = img } }
        return out
    }()
}

// MARK: Stage

struct BrawlStage: View {
    @ObservedObject var model: MiniGameModel
    @ObservedObject var run: BrawlRun
    let unit: CGFloat
    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                let t = run.time(ctx.date)
                let wall = ctx.date.timeIntervalSinceReferenceDate
                Canvas { g, _ in
                    painter.with(t: t, wall: wall).paint(&g)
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

    func paint(_ g: inout GraphicsContext) {
        guard let fight else {
            drawArena(&g, ft: 0)
            drawLineup(&g)
            return
        }
        let ft = max(0, t)
        let shake = cameraShake(fight: fight, ft: ft)
        var scene = g
        scene.translateBy(x: shake.x, y: shake.y)

        drawArena(&scene, ft: ft)
        drawCraters(&scene, fight, ft: ft)
        let snaps = fight.interpolated(at: ft)
        let prevSnaps = fight.interpolated(at: max(0, ft - 0.08))
        drawItems(&scene, fight)
        drawWarnings(&scene, fight)

        // Monsters & fighters, sorted back-to-front by Y depth.
        let order = fight.fighters.indices.sorted { snaps[$0].y < snaps[$1].y }
        for i in order { drawFighter(&scene, fight, i, snaps[i], prevSnaps[i], ft) }
        drawEffects(&scene, fight, snaps, ft)
        for i in order where snaps[i].alive || (fight.outAt[i].map { ft - $0 < 0.35 } ?? false) {
            drawTag(&scene, fight, i, snaps[i], ft)
        }
    }

    // MARK: Floating Colosseum Platform & Dynamic Crumbling Collapse

    private func drawArena(_ g: inout GraphicsContext, ft: Double) {
        let ring = fight == nil ? 1.0 : MonsterBrawl.ring(at: ft)
        let r = CGFloat(ring)

        // 1. Warm volcanic chasm up-lighting glowing beneath the floating island
        let glowRect = ellipse(max(0.55, r * 1.15), dy: 82)
        let abyssPulse = 0.72 + 0.28 * sin(wall * 2.6)
        g.fill(Path(ellipseIn: glowRect), with: .radialGradient(
            Gradient(colors: [
                Color(red: 1.0, green: 0.42, blue: 0.12).opacity((ring < 0.99 ? 0.32 : 0.18) * abyssPulse),
                Color(red: 0.72, green: 0.18, blue: 0.08).opacity(0.08 * abyssPulse),
                .clear
            ]),
            center: CGPoint(x: glowRect.midX, y: glowRect.midY),
            startRadius: 10 * unit,
            endRadius: glowRect.width * 0.54
        ))

        // Calibrated full-island placement so MiniGameBrawlPlatform's gilded rim aligns to (640, 470, rx:450, ry:196)
        let fullPlatRect = CGRect(
            x: (Self.center.x - 498) * unit,
            y: (Self.center.y - 208) * unit + floatOffsetY,
            width: 996 * unit,
            height: 610 * unit
        )

        if ring >= 0.999 {
            // Intact floating stone colosseum island
            if let plat = BrawlArt.platform {
                g.draw(Image(uiImage: plat).interpolation(.none), in: fullPlatRect)
            } else {
                drawFallbackPlatform(&g, ring: 1.0)
            }
            // Subtle warm golden arena shimmer around the inner battle ring
            let ringGlow = 0.20 + 0.12 * sin(wall * 2.2)
            g.stroke(Path(ellipseIn: ellipse(0.96)), with: .color(MiniGamePalette.goldBright.opacity(ringGlow)), lineWidth: 2 * unit)
        } else {
            // 2. Active Collapse: outer rim crumbles away into the glowing abyss!
            // Faint ghostly boundary of the original colosseum perimeter
            g.stroke(Path(ellipseIn: ellipse(1.0)),
                     with: .color(Color(red: 1.0, green: 0.48, blue: 0.18).opacity(0.16)),
                     style: StrokeStyle(lineWidth: 2 * unit, dash: [10 * unit, 10 * unit]))

            // Rising chasm embers across the collapsed outer void
            for i in 0..<18 {
                let seed = Double(i) * 7.31 + 1.9
                let ang = seed * 2.4 + wall * 0.15
                let rr = ring + (1.04 - ring) * (0.15 + 0.85 * ((sin(seed * 3.7) * 0.5 + 0.5)))
                let age = (wall * (0.7 + Double(i % 4) * 0.22) + seed).truncatingRemainder(dividingBy: 1.0)
                let base = p(cos(ang) * rr, sin(ang) * rr)
                let ex = base.x + CGFloat(sin(age * 6 + seed) * 10) * unit
                let ey = base.y + CGFloat(45 - age * 115) * unit
                let er = CGFloat((1 - age) * 3.8 + 1.2) * unit
                let col = i % 2 == 0 ? Color(red: 1.0, green: 0.72, blue: 0.24) : Color(red: 1.0, green: 0.34, blue: 0.10)
                g.fill(Path(ellipseIn: CGRect(x: ex - er, y: ey - er, width: er * 2, height: er * 2)),
                       with: .color(col.opacity((1 - age) * 0.78)))
            }

            // Authentic HD-2D pixel-art cliff underside scaled cleanly to the live shrinking `ring` radius!
            let topRect = ellipse(r)
            let scaledPlatRect = CGRect(
                x: (Self.center.x - 498 * r) * unit,
                y: (Self.center.y - 208 * r) * unit + floatOffsetY,
                width: 996 * r * unit,
                height: 610 * r * unit
            )
            let pulse = 0.55 + 0.45 * sin(wall * 7.5)
            if let plat = BrawlArt.platform {
                g.draw(Image(uiImage: plat).interpolation(.none), in: scaledPlatRect)
            } else {
                drawFallbackPlatform(&g, ring: ring)
            }

            // Clip the unscaled sandstone-gold flagstones cleanly to the live remaining `ring` ellipse so
            // the floor tiles stay crisp at real scale while the outer rim genuinely crumbles away!
            g.drawLayer { layer in
                layer.clip(to: Path(ellipseIn: topRect))
                if let plat = BrawlArt.platform {
                    layer.draw(Image(uiImage: plat).interpolation(.none), in: fullPlatRect)
                } else {
                    drawFallbackPlatform(&layer, ring: ring)
                }
                // Warm scorching heat gradient creeping inward from the crumbling magma edge
                layer.stroke(Path(ellipseIn: topRect), with: .color(Color(red: 1.0, green: 0.30, blue: 0.08).opacity(0.32 + 0.22 * pulse)), lineWidth: 14 * unit)
            }

            // Crisp molten fracture seam around the live collapsing edge
            g.stroke(Path(ellipseIn: topRect), with: .color(Color(red: 0.22, green: 0.12, blue: 0.08)), lineWidth: 5.5 * unit)
            g.stroke(Path(ellipseIn: topRect), with: .color(Color(red: 1.0, green: 0.46, blue: 0.12).opacity(0.75 + 0.25 * pulse)), lineWidth: 3.0 * unit)
            g.stroke(Path(ellipseIn: ellipse(r, grow: -2)), with: .color(Color(red: 1.0, green: 0.88, blue: 0.46).opacity(0.60 * pulse)), lineWidth: 1.4 * unit)

            // Falling sandstone rubble chunks breaking off the rim and tumbling into the abyss!
            if ring > MonsterBrawl.finalRing + 0.005 {
                for i in 0..<14 {
                    let seed = Double(i) * 11.73 + 3.1
                    let cycle = (wall * (0.85 + Double(i % 3) * 0.25) + seed).truncatingRemainder(dividingBy: 1.0)
                    let ang = (seed * 4.3 + floor(wall * 0.85 + seed) * 1.9).truncatingRemainder(dividingBy: 2 * .pi)
                    let start = p(cos(ang) * (ring + 0.02), sin(ang) * (ring + 0.02))
                    let driftX = CGFloat(cos(ang) * 28 * cycle) * unit
                    let dropY = CGFloat(cycle * cycle * 170) * unit
                    let sz = CGFloat((7.0 + Double(i % 4) * 3.5) * (1.0 - cycle * 0.45)) * unit
                    let alpha = max(0, 1.0 - max(0, cycle - 0.55) / 0.45)
                    var chunkCtx = g
                    chunkCtx.opacity = alpha
                    chunkCtx.translateBy(x: start.x + driftX, y: start.y + dropY)
                    chunkCtx.rotate(by: .radians(seed + cycle * (i % 2 == 0 ? 5.5 : -5.5)))
                    let rock = CGRect(x: -sz * 0.6, y: -sz * 0.45, width: sz * 1.2, height: sz * 0.9)
                    chunkCtx.fill(Path(roundedRect: rock, cornerRadius: 2 * unit),
                                  with: .color(i % 3 == 0 ? Color(red: 0.72, green: 0.58, blue: 0.40) : Color(red: 0.44, green: 0.36, blue: 0.30)))
                    chunkCtx.stroke(Path(roundedRect: rock, cornerRadius: 2 * unit),
                                    with: .color(cycle < 0.25 ? Color(red: 1.0, green: 0.52, blue: 0.14) : Color(red: 0.16, green: 0.11, blue: 0.09)),
                                    lineWidth: 1.4 * unit)
                }
            }
        }
    }

    private func drawFallbackPlatform(_ g: inout GraphicsContext, ring: Double) {
        g.fill(Path(ellipseIn: ellipse(CGFloat(ring))), with: .radialGradient(
            Gradient(colors: [Color(red: 0.88, green: 0.76, blue: 0.55), Color(red: 0.70, green: 0.56, blue: 0.36)]),
            center: CGPoint(x: Self.center.x * unit, y: Self.center.y * unit),
            startRadius: 0, endRadius: Self.rx * unit
        ))
    }

    // MARK: Persistent Meteor & Bomb Scorch Craters

    private func drawCraters(_ g: inout GraphicsContext, _ fight: MonsterBrawl, ft: Double) {
        let ring = MonsterBrawl.ring(at: ft)
        let clipPath = Path(ellipseIn: ellipse(CGFloat(ring)))
        g.drawLayer { layer in
            layer.clip(to: clipPath)
            for e in fight.events where e.time <= ft && e.time > ft - 12.0 {
                let pos: (Double, Double)?
                let radiusScale: CGFloat
                switch e.kind {
                case let .meteor(x, y): pos = (x, y); radiusScale = 1.0
                case let .bomb(_, x, y): pos = (x, y); radiusScale = 0.78
                default: pos = nil; radiusScale = 1
                }
                guard let (x, y) = pos else { continue }
                let age = ft - e.time
                let fade = age < 8.5 ? 1.0 : max(0, 1.0 - (age - 8.5) / 3.5)
                let c = p(x, y)
                let w = 138 * unit * radiusScale
                let h = 72 * unit * radiusScale
                let rect = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
                var ctx = layer
                ctx.opacity = 0.82 * fade
                if let img = BrawlArt.crater {
                    ctx.draw(Image(uiImage: img).interpolation(.none), in: rect)
                } else {
                    ctx.fill(Path(ellipseIn: rect), with: .color(.black.opacity(0.45)))
                }
                // Molten afterglow cools over first 2.2s
                if age < 2.2 {
                    let heat = 1.0 - age / 2.2
                    ctx.fill(Path(ellipseIn: rect.insetBy(dx: w * 0.16, dy: h * 0.16)),
                             with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.56, blue: 0.14).opacity(0.55 * heat), .clear]),
                                                   center: c, startRadius: 2 * unit, endRadius: w * 0.36))
                }
            }
        }
    }

    // MARK: Pre-fight Lineup

    private func drawLineup(_ g: inout GraphicsContext) {
        let n = entries.count
        let order = (0..<n).sorted { i, j in
            let ai = -Double.pi / 2 + 2 * .pi * Double(i) / Double(max(1, n))
            let aj = -Double.pi / 2 + 2 * .pi * Double(j) / Double(max(1, n))
            return sin(ai) < sin(aj)
        }
        for i in order {
            let e = entries[i]
            let a = -Double.pi / 2 + 2 * .pi * Double(i) / Double(max(1, n))
            let foot = p(cos(a) * 0.72, sin(a) * 0.72)
            let h = Self.spriteHeight(tier: e.tier) * unit
            let spec = MonsterVisualSpec.find(e.species) ?? MonsterVisualSpec(id: e.species)
            let idx = spec.frame(time: wall + Double(i) * 0.37, attackAge: nil, castAge: nil, hurtAge: nil)
            // Subtle colored selection pedestal ring under each contender
            let look = looks[e.id]
            let ringR = h * 0.42
            g.stroke(Path(ellipseIn: CGRect(x: foot.x - ringR, y: foot.y - ringR * 0.32, width: ringR * 2, height: ringR * 0.64)),
                     with: .color((look?.tint ?? MiniGamePalette.gold).opacity(0.65)), lineWidth: 2.5 * unit)
            drawSprite(&g, e.species, idx, death: false, foot: foot, height: h, mirrored: cos(a) < 0)
            label(&g, "\(look?.name ?? e.name) · \(e.power)", at: CGPoint(x: foot.x, y: foot.y - h * 0.96), tint: look?.tint ?? .gray, size: 15)
            label(&g, "\(MonsterBrawl.tierNames[e.tier]) · \(look?.monster ?? "")", at: CGPoint(x: foot.x, y: foot.y + 18 * unit), tint: Self.tierColor(e.tier).opacity(0.92), size: 12)
        }
    }

    // MARK: Fighter Sprites, Motion Juice & Buff Auras

    private func drawSprite(_ g: inout GraphicsContext, _ species: String, _ index: Int, death: Bool, foot: CGPoint, height h: CGFloat, mirrored: Bool,
                            opacity: Double = 1, flash: Double = 0, rotation: Double = 0, shadow: Bool = true,
                            scaleX: CGFloat = 1, scaleY: CGFloat = 1, tintOverlay: Color? = nil) {
        guard let img = MeadowMonsterFrames.image(species, index: index, death: death) else { return }
        let w = death ? h * 2 : h * 1.5, hh = death ? h * 1.25 : h
        let footX = 178.5 / 256 * h, footY = 240.0 / 256 * h
        if shadow {
            let sw = h * 0.66 * scaleX, sh = h * 0.17
            g.fill(Path(ellipseIn: CGRect(x: foot.x - sw / 2, y: foot.y - sh * 0.45, width: sw, height: sh)),
                   with: .color(.black.opacity(0.32 * opacity)))
        }
        var c = g
        c.opacity = opacity
        c.translateBy(x: foot.x, y: foot.y)
        if rotation != 0 { c.translateBy(x: 0, y: -h * 0.45); c.rotate(by: .radians(rotation)); c.translateBy(x: 0, y: h * 0.45) }
        c.scaleBy(x: (mirrored ? -1 : 1) * scaleX, y: scaleY)
        let rect = CGRect(x: -footX, y: -footY - (death ? (hh - h) : 0), width: w, height: hh)
        let image = Image(uiImage: img).interpolation(.none)
        c.draw(image, in: rect)
        if let tintOverlay {
            c.drawLayer { l in
                l.addFilter(.colorMultiply(tintOverlay))
                l.opacity = 0.55 * opacity
                l.draw(image, in: rect)
            }
        }
        if flash > 0.01 {
            c.drawLayer { l in
                l.addFilter(.colorMultiply(.white))
                l.addFilter(.brightness(0.9 * flash))
                l.opacity = flash
                l.draw(image, in: rect)
            }
        }
    }

    private func drawFighter(_ g: inout GraphicsContext, _ fight: MonsterBrawl, _ i: Int, _ s: MonsterBrawl.Snap, _ prev: MonsterBrawl.Snap, _ ft: Double) {
        let f = fight.fighters[i]
        let spec = MonsterVisualSpec.find(f.species) ?? MonsterVisualSpec(id: f.species)
        let h = Self.spriteHeight(tier: f.tier) * unit * (s.giant ? 1.44 : 1)
        let baseFoot = p(s.x, s.y)
        let mirrored = s.facing > 0

        // Eliminated: KO death dissolve OR dramatic ring-out fly-off with spinning star trail!
        if let out = fight.outAt[i], ft >= out {
            let age = ft - out
            if fight.outReason[i] == .knockedOut {
                guard age < MonsterVisualSpec.deathDuration else { return }
                let deathFlash = age < 0.16 ? (1 - age / 0.16) * 0.8 : 0
                drawSprite(&g, f.species, MonsterVisualSpec.deathFrame(age), death: true, foot: baseFoot, height: h, mirrored: mirrored, flash: deathFlash)
            } else {
                guard age < 1.25 else { return }
                let k = age / 1.25
                // Parabolic arc soaring up then plunging into the chasm!
                let lift = CGFloat(sin(min(1, k * 1.35) * .pi)) * 120 * unit - CGFloat(max(0, k - 0.35) * max(0, k - 0.35)) * 420 * unit
                let flyFoot = CGPoint(x: baseFoot.x, y: baseFoot.y - lift)
                // Spinning launch star-trail behind flying fighter
                for tIdx in 1...4 {
                    let tk = max(0, k - Double(tIdx) * 0.045)
                    let tLift = CGFloat(sin(min(1, tk * 1.35) * .pi)) * 120 * unit - CGFloat(max(0, tk - 0.35) * max(0, tk - 0.35)) * 420 * unit
                    let tSnap = fight.interpolated(at: max(out, ft - Double(tIdx) * 0.055))[i]
                    let tp = p(tSnap.x, tSnap.y)
                    let sr = CGFloat(max(2.5, (1 - k) * (10 - Double(tIdx) * 1.8))) * unit
                    g.fill(Path(ellipseIn: CGRect(x: tp.x - sr, y: tp.y - tLift - h * 0.4 - sr, width: sr * 2, height: sr * 2)),
                           with: .color(Color(red: 1.0, green: 0.78, blue: 0.28).opacity((1 - k) * (0.75 - Double(tIdx) * 0.14))))
                }
                let hurtIdx = 48 + min(7, Int(age * 20) % 8)
                drawSprite(&g, f.species, hurtIdx, death: false, foot: flyFoot, height: h * CGFloat(max(0.35, 1 - 0.55 * k)), mirrored: mirrored,
                           opacity: max(0, 1 - k * k), flash: 0.38, rotation: Double(s.x >= 0 ? 1 : -1) * age * 9.5, shadow: false)
            }
            return
        }

        let attack = BrawlRun.last(attackTimes[i], before: ft).map { ft - $0 }
        let hurt = BrawlRun.last(hurtTimes[i], before: ft).map { ft - $0 }
        let idx = spec.frame(time: ft + Double(i) * 0.41, attackAge: attack, castAge: nil, hurtAge: hurt)
        let flash = hurt.map { $0 < 0.15 ? 1 - $0 / 0.15 : 0 } ?? 0

        // Attack lunge forward + subtle hop, and elastic squash-and-stretch on hit!
        var foot = baseFoot
        var sx: CGFloat = 1, sy: CGFloat = 1
        if let a = attack, a >= 0 && a < 0.34 {
            let k = sin((a / 0.34) * .pi)
            foot.x += CGFloat(s.facing) * CGFloat(k) * h * 0.16
            foot.y -= CGFloat(k) * h * 0.05
            sx = 1 + CGFloat(k) * 0.09
            sy = 1 - CGFloat(k) * 0.05
        }
        if let hu = hurt, hu >= 0 && hu < 0.24 {
            let k = sin((hu / 0.24) * .pi)
            sx = 1 + CGFloat(k) * 0.18
            sy = 1 - CGFloat(k) * 0.14
        }

        // Velocity dust clouds & Haste cyan speed-ghosts!
        let vx = s.x - prev.x, vy = s.y - prev.y
        let speedMag = hypot(vx, vy)
        if speedMag > 0.022 {
            let prevFoot = p(prev.x, prev.y)
            // Haste wind-ghost afterimage & cyan ribbons
            if s.haste {
                drawSprite(&g, f.species, idx, death: false, foot: prevFoot, height: h, mirrored: mirrored,
                           opacity: 0.32, shadow: false, tintOverlay: Color(red: 0.35, green: 0.92, blue: 1.0))
                var streak = Path()
                streak.move(to: CGPoint(x: prevFoot.x, y: prevFoot.y - h * 0.42))
                streak.addLine(to: CGPoint(x: foot.x, y: foot.y - h * 0.42))
                g.stroke(streak, with: .linearGradient(Gradient(colors: [.clear, Color.cyan.opacity(0.65)]),
                                                       startPoint: CGPoint(x: prevFoot.x, y: prevFoot.y - h * 0.42),
                                                       endPoint: CGPoint(x: foot.x, y: foot.y - h * 0.42)), lineWidth: 5 * unit)
            }
            // Knockback / sprint sandstone dust puffs!
            let dustCount = speedMag > 0.075 ? 3 : 1
            for d in 0..<dustCount {
                let frac = Double(d + 1) / Double(dustCount + 1)
                let dx = foot.x + (prevFoot.x - foot.x) * CGFloat(frac * 1.4) + CGFloat(sin(wall * 20 + Double(i * 7 + d)) * 6) * unit
                let dy = foot.y + (prevFoot.y - foot.y) * CGFloat(frac * 1.4) - CGFloat(d * 4) * unit
                let dr = CGFloat(speedMag > 0.075 ? Double(11 - d * 2) : 6.5) * unit
                g.fill(Path(ellipseIn: CGRect(x: dx - dr, y: dy - dr * 0.65, width: dr * 2, height: dr * 1.3)),
                       with: .color(Color(red: 0.94, green: 0.86, blue: 0.72).opacity(speedMag > 0.075 ? 0.48 : 0.28)))
            }
        }

        // Ground Buff Auras (under sprite)
        if s.giant {
            let gp = 0.7 + 0.3 * sin(wall * 5)
            let gr = h * 0.46
            g.fill(Path(ellipseIn: CGRect(x: foot.x - gr, y: foot.y - gr * 0.34, width: gr * 2, height: gr * 0.68)),
                   with: .radialGradient(Gradient(colors: [Color(red: 0.68, green: 0.34, blue: 0.96).opacity(0.38 * gp), .clear]),
                                         center: foot, startRadius: 4 * unit, endRadius: gr))
            g.stroke(Path(ellipseIn: CGRect(x: foot.x - gr * 0.92, y: foot.y - gr * 0.30, width: gr * 1.84, height: gr * 0.60)),
                     with: .color(MiniGamePalette.goldBright.opacity(0.55 * gp)), lineWidth: 2.2 * unit)
        }
        if s.power {
            let pp = 0.65 + 0.35 * sin(wall * 9 + Double(i))
            let pr = h * 0.44
            g.fill(Path(ellipseIn: CGRect(x: foot.x - pr, y: foot.y - pr * 0.32, width: pr * 2, height: pr * 0.64)),
                   with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.34, blue: 0.14).opacity(0.45 * pp), .clear]),
                                         center: foot, startRadius: 2 * unit, endRadius: pr))
            // Rising fiery battle embers around empowered fighter
            for em in 0..<5 {
                let age = (wall * 1.8 + Double(i) * 0.7 + Double(em) * 0.2).truncatingRemainder(dividingBy: 1.0)
                let ex = foot.x + CGFloat(sin(age * 7 + Double(em) * 2.1)) * h * 0.32
                let ey = foot.y - CGFloat(age) * h * 0.82
                let er = CGFloat((1 - age) * 4.2 + 1.2) * unit
                g.fill(Path(ellipseIn: CGRect(x: ex - er, y: ey - er, width: er * 2, height: er * 2)),
                       with: .color(age < 0.4 ? Color.yellow.opacity((1 - age) * 0.9) : Color.orange.opacity((1 - age) * 0.85)))
            }
        }
        if s.haste {
            let hr = h * 0.42
            let rot = wall * 5.2 + Double(i)
            for arcIdx in 0..<2 {
                let startA = rot + Double(arcIdx) * .pi
                var arc = Path()
                for step in 0...8 {
                    let a = startA + Double(step) * 0.22
                    let pt = CGPoint(x: foot.x + CGFloat(cos(a)) * hr, y: foot.y + CGFloat(sin(a)) * hr * 0.32)
                    if step == 0 { arc.move(to: pt) } else { arc.addLine(to: pt) }
                }
                g.stroke(arc, with: .color(Color(red: 0.32, green: 0.95, blue: 1.0).opacity(0.82)), lineWidth: 2.5 * unit)
            }
        }

        // Back layer of PixelFX shield if shielded
        if s.shield > 0.5 {
            drawLoopFX(&g, "shieldIdle", time: wall + Double(i) * 0.3, at: foot, scale: h / 56.0, frontOnly: false, backOnly: true)
        }

        // Main animated monster sprite!
        drawSprite(&g, f.species, idx, death: false, foot: foot, height: h, mirrored: mirrored, flash: flash, scaleX: sx, scaleY: sy)

        // Front layer of PixelFX shield if shielded
        if s.shield > 0.5 {
            drawLoopFX(&g, "shieldIdle", time: wall + Double(i) * 0.3, at: foot, scale: h / 56.0, frontOnly: true, backOnly: false)
        }
    }

    // MARK: Nameplate, HP & Shield Bar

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

    private func drawItems(_ g: inout GraphicsContext, _ fight: MonsterBrawl) {
        for it in fight.items where it.spawn <= t && (it.gone ?? .infinity) > t {
            let age = t - it.spawn
            // Elastic spring pop-in!
            let u = min(1, age / 0.32)
            let pop = u < 1 ? (1 + 2.4 * pow(u - 1, 3) + 1.4 * pow(u - 1, 2)) : 1.0
            let c = p(it.x, it.y)
            let bob = CGFloat(sin(wall * 4.2 + Double(it.id) * 1.3)) * 6 * unit
            let look = Self.itemLook(it.kind)
            let pulse = 0.65 + 0.35 * sin(wall * 5.8 + Double(it.id))

            // Grounded shadow + pulsing colored magic beacon ring on stone floor
            let rShadow = 22 * unit * CGFloat(max(0.2, pop))
            g.fill(Path(ellipseIn: CGRect(x: c.x - rShadow, y: c.y - rShadow * 0.34, width: rShadow * 2, height: rShadow * 0.68)),
                   with: .color(.black.opacity(0.32)))
            let rHalo = 28 * unit * CGFloat(0.92 + 0.14 * pulse) * CGFloat(max(0.2, pop))
            g.fill(Path(ellipseIn: CGRect(x: c.x - rHalo, y: c.y - rHalo * 0.40, width: rHalo * 2, height: rHalo * 0.80)),
                   with: .radialGradient(Gradient(colors: [look.glow.opacity(0.55 * pulse), look.color.opacity(0.18 * pulse), .clear]),
                                         center: c, startRadius: 2 * unit, endRadius: rHalo))
            g.stroke(Path(ellipseIn: CGRect(x: c.x - rHalo * 0.82, y: c.y - rHalo * 0.32, width: rHalo * 1.64, height: rHalo * 0.64)),
                     with: .color(look.glow.opacity(0.75 * pulse)), lineWidth: 1.8 * unit)

            // Crisp custom HD-2D pixel-art power-up sprite!
            let sz = 54 * unit * CGFloat(max(0.15, pop))
            let sprCenter = CGPoint(x: c.x, y: c.y - 28 * unit + bob)
            if let img = BrawlArt.items[it.kind] {
                let aspect = img.size.width / max(1, img.size.height)
                let drawW = aspect >= 1 ? sz : sz * aspect
                let drawH = aspect >= 1 ? sz / aspect : sz
                let rect = CGRect(x: sprCenter.x - drawW / 2, y: sprCenter.y - drawH / 2, width: drawW, height: drawH)
                // Soft luminous aura behind sprite for instant TV readability
                g.fill(Path(ellipseIn: rect.insetBy(dx: -8 * unit, dy: -8 * unit)),
                       with: .radialGradient(Gradient(colors: [look.glow.opacity(0.38 * pulse), .clear]),
                                             center: sprCenter, startRadius: 4 * unit, endRadius: sz * 0.68))
                g.draw(Image(uiImage: img).interpolation(.none), in: rect)
            } else {
                let r = 18 * unit * CGFloat(max(0.3, pop))
                let ball = CGRect(x: sprCenter.x - r, y: sprCenter.y - r, width: r * 2, height: r * 2)
                g.fill(Path(ellipseIn: ball), with: .color(look.color))
                g.stroke(Path(ellipseIn: ball), with: .color(.white), lineWidth: 2 * unit)
            }

            // Orbiting pixel sparkle motes
            for sp in 0..<3 {
                let ang = wall * 3.4 + Double(it.id * 2) + Double(sp) * (2 * .pi / 3)
                let sx = sprCenter.x + CGFloat(cos(ang)) * 24 * unit
                let sy = sprCenter.y + CGFloat(sin(ang)) * 14 * unit
                let sr = 2.6 * unit
                g.fill(Path(ellipseIn: CGRect(x: sx - sr, y: sy - sr, width: sr * 2, height: sr * 2)),
                       with: .color(Color.white.opacity(0.85 * pulse)))
            }
        }
    }

    // MARK: Flaming Pixel-Art Meteors & Runic Target Reticles

    private func drawWarnings(_ g: inout GraphicsContext, _ fight: MonsterBrawl) {
        for e in fight.events where e.time <= t && e.time > t - 1.35 {
            guard case let .meteorWarning(x, y) = e.kind else { continue }
            let k = min(1, max(0, (t - e.time) / 1.3))
            let c = p(x, y)
            let rx = 0.24 * Self.rx * unit, ry = 0.24 * Self.ry * unit
            let zone = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
            let flash = 0.6 + 0.4 * sin(wall * 16)

            // Danger fill + expanding impact fill + rotating dashed crimson-gold runic reticle
            g.fill(Path(ellipseIn: zone), with: .color(Color(red: 0.96, green: 0.16, blue: 0.08).opacity(0.14 + 0.20 * k)))
            g.fill(Path(ellipseIn: zone.insetBy(dx: rx * (1 - k), dy: ry * (1 - k))),
                   with: .color(Color(red: 1.0, green: 0.54, blue: 0.14).opacity(0.24 + 0.24 * k)))
            g.stroke(Path(ellipseIn: zone),
                     with: .color(Color(red: 1.0, green: 0.26, blue: 0.14).opacity(0.75 + 0.25 * flash)),
                     lineWidth: 3.2 * unit)
            g.stroke(Path(ellipseIn: zone.insetBy(dx: 8 * unit, dy: 4 * unit)),
                     with: .color(MiniGamePalette.goldBright.opacity(0.72 * flash)),
                     style: StrokeStyle(lineWidth: 2 * unit, dash: [8 * unit, 8 * unit], dashPhase: CGFloat(wall * 45) * unit))

            // Four closing target crosshairs
            let aim = (1 - k) * 0.45 + 0.35
            for aIdx in 0..<4 {
                let ang = Double(aIdx) * .pi / 2 + wall * 1.4
                let pOut = CGPoint(x: c.x + CGFloat(cos(ang)) * rx * 1.04, y: c.y + CGFloat(sin(ang)) * ry * 1.04)
                let pIn = CGPoint(x: c.x + CGFloat(cos(ang)) * rx * CGFloat(aim), y: c.y + CGFloat(sin(ang)) * ry * CGFloat(aim))
                var seg = Path(); seg.move(to: pOut); seg.addLine(to: pIn)
                g.stroke(seg, with: .color(Color(red: 1.0, green: 0.88, blue: 0.44).opacity(0.9)), lineWidth: 2.5 * unit)
            }

            // Approaching meteor shadow darkening on the ground + plunging HD-2D flaming meteor!
            if k > 0.52 {
                let fall = CGFloat((k - 0.52) / 0.48)
                let sRad = (16 + 34 * fall) * unit
                g.fill(Path(ellipseIn: CGRect(x: c.x - sRad, y: c.y - sRad * 0.42, width: sRad * 2, height: sRad * 0.84)),
                       with: .color(.black.opacity(0.18 + 0.42 * Double(fall))))

                // Match trajectory & fiery comet cone to MiniGameBrawlMeteor's natural ~48° upper-right flame tail!
                let rock = CGPoint(x: c.x + (1 - fall) * 350 * unit, y: c.y - (1 - fall) * 400 * unit)
                let tailEnd = CGPoint(x: rock.x + 175 * unit, y: rock.y - 200 * unit)
                var trail = Path(); trail.move(to: rock); trail.addLine(to: tailEnd)
                g.stroke(trail, with: .linearGradient(
                    Gradient(colors: [Color(red: 1.0, green: 0.76, blue: 0.22).opacity(0.72), Color(red: 1.0, green: 0.34, blue: 0.08).opacity(0.32), .clear]),
                    startPoint: rock, endPoint: tailEnd
                ), style: StrokeStyle(lineWidth: 26 * unit, lineCap: .round))

                // Streaming incandescent ember sparks aligned along the 48° comet wake
                for em in 0..<10 {
                    let frac = Double(em + 1) / 11.0
                    let ex = rock.x + CGFloat(frac * 185 + sin(wall * 32 + Double(em) * 2.1) * 14) * unit
                    let ey = rock.y - CGFloat(frac * 212 + cos(wall * 28 + Double(em) * 1.7) * 12) * unit
                    let er = CGFloat((1 - frac) * 5.2 + 1.4) * unit
                    g.fill(Path(ellipseIn: CGRect(x: ex - er, y: ey - er, width: er * 2, height: er * 2)),
                           with: .color(em % 2 == 0 ? Color.yellow.opacity(0.92) : Color.orange.opacity(0.86)))
                }

                // Crisp HD-2D Flaming Meteor sprite!
                let mSize = (112 + 14 * sin(wall * 36)) * unit
                if let img = BrawlArt.meteor {
                    let rect = CGRect(x: rock.x - mSize * 0.32, y: rock.y - mSize * 0.68, width: mSize, height: mSize * (img.size.height / max(1, img.size.width)))
                    g.draw(Image(uiImage: img).interpolation(.none), in: rect)
                } else {
                    g.fill(Path(ellipseIn: CGRect(x: rock.x - 24 * unit, y: rock.y - 24 * unit, width: 48 * unit, height: 48 * unit)),
                           with: .radialGradient(Gradient(colors: [.yellow, .orange, .red]), center: rock, startRadius: 0, endRadius: 24 * unit))
                }
            }
        }
    }

    // MARK: PixelFX Helpers & Floating Combat Callouts

    private func fx(_ g: inout GraphicsContext, _ clipID: String, age: Double, at anchor: CGPoint, scale: CGFloat, direction: CGFloat = 1) {
        guard age >= 0, let clip = MeadowPixelFX.clips[clipID] else { return }
        let frames = MeadowPixelFX.images(clip)
        let f = Int(age * 20)
        guard f < clip.n, !frames.isEmpty else { return }
        let w = CGFloat(clip.w) * scale, h = CGFloat(clip.h) * scale
        var c = g
        c.translateBy(x: anchor.x, y: anchor.y)
        if direction < 0 { c.scaleBy(x: -1, y: 1) }
        let rect = CGRect(x: -CGFloat(clip.ox) * scale, y: -CGFloat(clip.oy) * scale, width: w, height: h)
        if clip.back, f < frames.count { c.draw(Image(uiImage: UIImage(cgImage: frames[f])).interpolation(.none), in: rect) }
        let fi = (clip.back ? clip.n : 0) + f
        if clip.front, fi < frames.count { c.draw(Image(uiImage: UIImage(cgImage: frames[fi])).interpolation(.none), in: rect) }
    }

    private func drawLoopFX(_ g: inout GraphicsContext, _ clipID: String, time: Double, at anchor: CGPoint, scale: CGFloat, frontOnly: Bool, backOnly: Bool) {
        guard let clip = MeadowPixelFX.clips[clipID], clip.n > 0 else { return }
        let frames = MeadowPixelFX.images(clip)
        guard !frames.isEmpty else { return }
        let f = ((Int(time * 20) % clip.n) + clip.n) % clip.n
        let w = CGFloat(clip.w) * scale, h = CGFloat(clip.h) * scale
        let rect = CGRect(x: anchor.x - CGFloat(clip.ox) * scale, y: anchor.y - CGFloat(clip.oy) * scale, width: w, height: h)
        if !frontOnly, clip.back, f < frames.count {
            g.draw(Image(uiImage: UIImage(cgImage: frames[f])).interpolation(.none), in: rect)
        }
        let fi = (clip.back ? clip.n : 0) + f
        if !backOnly, clip.front, fi < frames.count {
            g.draw(Image(uiImage: UIImage(cgImage: frames[fi])).interpolation(.none), in: rect)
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
    private func drawRingOutBeam(_ g: inout GraphicsContext, at edge: CGPoint, dx: Double, dy: Double, age: Double) {
        guard age >= 0 && age < 0.72 else { return }
        let k = age / 0.72
        let fade = max(0, 1 - k * k)
        // Beam aims back INWARD toward center from the edge where the fighter flew off!
        let ang = atan2(-dy, -dx)
        let beamLen = CGFloat(240 + 210 * min(1, k * 2.5)) * unit
        let beamHalfW = CGFloat((1 - k * 0.65) * 68) * unit
        var ctx = g
        ctx.translateBy(x: edge.x, y: edge.y)
        ctx.rotate(by: .radians(ang))

        // Outer blazing orange-gold light cone
        var cone = Path()
        cone.move(to: .zero)
        cone.addLine(to: CGPoint(x: beamLen, y: -beamHalfW))
        cone.addLine(to: CGPoint(x: beamLen * 1.08, y: 0))
        cone.addLine(to: CGPoint(x: beamLen, y: beamHalfW))
        cone.closeSubpath()
        ctx.fill(cone, with: .linearGradient(
            Gradient(colors: [Color.white.opacity(0.95 * fade), Color(red: 1.0, green: 0.74, blue: 0.22).opacity(0.75 * fade), Color(red: 1.0, green: 0.32, blue: 0.08).opacity(0.25 * fade), .clear]),
            startPoint: .zero, endPoint: CGPoint(x: beamLen * 1.08, y: 0)
        ))

        // Inner incandescent white core beam
        var core = Path()
        core.move(to: .zero)
        core.addLine(to: CGPoint(x: beamLen * 0.85, y: -beamHalfW * 0.36))
        core.addLine(to: CGPoint(x: beamLen * 0.92, y: 0))
        core.addLine(to: CGPoint(x: beamLen * 0.85, y: beamHalfW * 0.36))
        core.closeSubpath()
        ctx.fill(core, with: .linearGradient(
            Gradient(colors: [Color.white.opacity(0.98 * fade), Color(red: 1.0, green: 0.96, blue: 0.72).opacity(0.55 * fade), .clear]),
            startPoint: .zero, endPoint: CGPoint(x: beamLen * 0.92, y: 0)
        ))

        // Expanding shockwave oval ring perpendicular to blast
        let rRing = CGFloat(22 + 125 * k) * unit
        ctx.stroke(Path(ellipseIn: CGRect(x: -rRing * 0.32, y: -rRing, width: rRing * 0.64, height: rRing * 2)),
                   with: .color(Color(red: 1.0, green: 0.86, blue: 0.38).opacity(0.85 * fade)), lineWidth: CGFloat(6 * (1 - k) + 1.5) * unit)
    }

    // MARK: Combat Event VFX Layer

    private func drawEffects(_ g: inout GraphicsContext, _ fight: MonsterBrawl, _ snaps: [MonsterBrawl.Snap], _ ft: Double) {
        func chest(_ i: Int) -> CGPoint {
            let h = Self.spriteHeight(tier: fight.fighters[i].tier) * unit * (snaps[i].giant ? 1.44 : 1)
            let foot = p(snaps[i].x, snaps[i].y)
            return CGPoint(x: foot.x, y: foot.y - h * 0.46)
        }
        let px = 1.85 * unit
        var k = fight.events.count - 1
        while k >= 0, fight.events[k].time > ft { k -= 1 }
        while k >= 0, fight.events[k].time > ft - 2.4 {
            let e = fight.events[k]; k -= 1
            let age = ft - e.time
            switch e.kind {
            case let .hit(a, tg, dmg, crit):
                let dir: CGFloat = snaps[tg].x >= snaps[a].x ? 1 : -1
                let pt = chest(tg)
                if snaps[tg].shield > 0.5 {
                    fx(&g, "impacts_shield_block", age: age, at: pt, scale: px * 0.95, direction: -dir)
                }
                fx(&g, crit ? "impacts_crit_hit_3" : ((a + dmg) % 2 == 0 ? "impacts_hit_spark_10" : "impacts_blunt_hit_6"),
                   age: age, at: pt, scale: crit ? px * 1.25 : px, direction: dir)
                if crit && age < 0.25 {
                    let r = CGFloat(18 + (age / 0.25) * 62) * unit
                    g.stroke(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r * 0.72, width: r * 2, height: r * 1.44)),
                             with: .color(MiniGamePalette.goldBright.opacity((1 - age / 0.25) * 0.9)), lineWidth: 3.5 * unit)
                }
                if age < 1.0 {
                    floating(&g, crit ? "暴击 -\(dmg)!" : "-\(dmg)", at: CGPoint(x: pt.x, y: pt.y - 42 * unit),
                             age: age, color: crit ? MiniGamePalette.goldBright : .white, size: crit ? 32 : 22)
                }

            case let .dodge(_, tg):
                let foot = p(snaps[tg].x, snaps[tg].y)
                fx(&g, "wind_dash_step", age: age, at: foot, scale: px * 0.85, direction: CGFloat(snaps[tg].facing))
                if age < 0.95 {
                    floating(&g, "闪避!", at: CGPoint(x: chest(tg).x, y: chest(tg).y - 40 * unit),
                             age: age / 0.95, color: Color(red: 0.62, green: 0.96, blue: 1.0), size: 21)
                }

            case let .itemPicked(item, by):
                let it = fight.items[item]
                let foot = p(snaps[by].x, snaps[by].y)
                let clipID: String = {
                    switch it.kind {
                    case .power: "fire_ring_nova"
                    case .shield: "shieldForm"
                    case .heal: "nature_healing_bloom_24"
                    case .giant: "impacts_ground_slam_57"
                    case .haste: "wind_dash_step"
                    case .bomb: "impacts_heavy_landing_34"
                    }
                }()
                fx(&g, clipID, age: age, at: foot, scale: px * 1.05)
                if it.kind != .bomb { fx(&g, "collectRare", age: age, at: foot, scale: px * 0.9) }
                if age < 1.25 {
                    floating(&g, it.kind.title + "!", at: CGPoint(x: chest(by).x, y: chest(by).y - 62 * unit),
                             age: age / 1.25, color: Self.itemLook(it.kind).glow, size: 25)
                }

            case let .bomb(_, x, y):
                let pt = p(x, y)
                fx(&g, "bomb_firework_blast", age: age, at: pt, scale: px * 1.35)
                fx(&g, "bomb_star_smoke", age: age, at: pt, scale: px * 1.15)
                if age < 0.35 {
                    let r = CGFloat(24 + (age / 0.35) * 165) * unit
                    g.stroke(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r * 0.44, width: r * 2, height: r * 0.88)),
                             with: .color(Color(red: 1.0, green: 0.72, blue: 0.24).opacity((1 - age / 0.35) * 0.92)), lineWidth: 5 * unit)
                }

            case let .meteor(x, y):
                let pt = p(x, y)
                fx(&g, "impacts_ground_slam_57", age: age, at: pt, scale: px * 1.25)
                fx(&g, "explosions_plasma_blast", age: age, at: CGPoint(x: pt.x, y: pt.y - 26 * unit), scale: px * 1.45)
                if age < 0.40 {
                    let k = age / 0.40
                    let r = CGFloat(20 + k * 170) * unit
                    g.stroke(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r * 0.44, width: r * 2, height: r * 0.88)),
                             with: .color(Color(red: 1.0, green: 0.56, blue: 0.16).opacity((1 - k) * 0.95)), lineWidth: 6 * unit)
                }
                if age < 0.26 {
                    g.fill(Path(CGRect(x: -40 * unit, y: -40 * unit, width: 1360 * unit, height: 800 * unit)),
                           with: .color(Color(red: 1.0, green: 0.88, blue: 0.62).opacity(0.24 * (1 - age / 0.26))))
                }

            case let .ringOut(i, dx, dy):
                let at = p(fight.frame(at: e.time)[i].x, fight.frame(at: e.time)[i].y)
                drawRingOutBeam(&g, at: at, dx: dx, dy: dy, age: age)
                fx(&g, "explosions_small_explosion_59", age: age, at: at, scale: px * 1.1)
                if age < 1.45 {
                    floating(&g, "出界！", at: CGPoint(x: at.x, y: at.y - 92 * unit),
                             age: age / 1.45, color: Color(red: 1.0, green: 0.62, blue: 0.16), size: 40)
                }

            case let .knockedOut(i):
                let at = p(snaps[i].x, snaps[i].y)
                fx(&g, "explosions_small_explosion_59", age: age, at: CGPoint(x: at.x, y: at.y - 24 * unit), scale: px * 1.1)
                if age < 1.45 {
                    floating(&g, "倒下！", at: CGPoint(x: at.x, y: at.y - 92 * unit),
                             age: age / 1.45, color: Color(red: 1.0, green: 0.34, blue: 0.30), size: 36)
                }

            case .shrinkStarts, .itemSpawn, .meteorWarning:
                break
            }
        }
    }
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
                if let crown = BrawlArt.crown {
                    Image(uiImage: crown).resizable().interpolation(.none).scaledToFit().frame(width: 44 * unit, height: 34 * unit)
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
                        Image(uiImage: MeadowItemIcon.image(item, item: def)).resizable().interpolation(.none).frame(width: 38 * unit, height: 38 * unit)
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
