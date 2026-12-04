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
    nonisolated static func last(_ list: [Double], before t: Double) -> Double? {
        var lo = 0, hi = list.count
        while lo < hi { let m = (lo + hi) / 2; if list[m] <= t { lo = m + 1 } else { hi = m } }
        return lo > 0 ? list[lo - 1] : nil
    }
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
    private func p(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: (Self.center.x + CGFloat(x) * Self.rx) * unit, y: (Self.center.y + CGFloat(y) * Self.ry) * unit)
    }
    private func ellipse(_ r: CGFloat, dy: CGFloat = 0, grow: CGFloat = 0) -> CGRect {
        CGRect(x: (Self.center.x - Self.rx * r - grow) * unit, y: (Self.center.y - Self.ry * r - grow * 0.45 + dy) * unit,
               width: (2 * Self.rx * r + 2 * grow) * unit, height: (2 * Self.ry * r + grow * 0.9) * unit)
    }
    private static func spriteHeight(tier: Int) -> CGFloat { [88, 102, 116, 132, 150][min(4, max(0, tier))] }

    func paint(_ g: inout GraphicsContext) {
        drawArena(&g)
        guard let fight else { drawLineup(&g); return }
        let ft = max(0, t)
        let snaps = fight.interpolated(at: ft)
        drawItems(&g, fight)
        drawWarnings(&g, fight)
        // Monsters, back to front.
        let order = fight.fighters.indices.sorted { snaps[$0].y < snaps[$1].y }
        for i in order { drawFighter(&g, fight, i, snaps[i], ft) }
        drawEffects(&g, fight, snaps, ft)
        for i in order where snaps[i].alive || (fight.outAt[i].map { ft - $0 < 0.35 } ?? false) {
            drawTag(&g, fight, i, snaps[i], ft)
        }
    }

    // Arena floor and the crumbling edge.
    private func drawArena(_ g: inout GraphicsContext) {
        g.fill(Path(ellipseIn: ellipse(1.04, dy: 22)), with: .color(.black.opacity(0.32)))
        g.fill(Path(ellipseIn: ellipse(1.04)), with: .linearGradient(Gradient(colors: [Color(red: 0.62, green: 0.58, blue: 0.52), Color(red: 0.36, green: 0.32, blue: 0.29)]),
                                                                      startPoint: CGPoint(x: 0, y: (Self.center.y - Self.ry) * unit), endPoint: CGPoint(x: 0, y: (Self.center.y + Self.ry) * unit)))
        g.fill(Path(ellipseIn: ellipse(1)), with: .radialGradient(Gradient(colors: [Color(red: 0.86, green: 0.74, blue: 0.54), Color(red: 0.72, green: 0.58, blue: 0.38)]),
                                                                  center: CGPoint(x: Self.center.x * unit, y: Self.center.y * unit), startRadius: 0, endRadius: Self.rx * unit))
        for r in [0.66, 0.33] as [CGFloat] {
            g.stroke(Path(ellipseIn: ellipse(r)), with: .color(Color(red: 0.55, green: 0.42, blue: 0.26).opacity(0.35)), lineWidth: 2.5 * unit)
        }
        let ring = fight == nil ? 1 : MonsterBrawl.ring(at: max(0, t))
        if ring < 0.999 {
            var void = Path(ellipseIn: ellipse(1.04))
            void.addPath(Path(ellipseIn: ellipse(CGFloat(ring))))
            g.fill(void, with: .color(Color(red: 0.10, green: 0.06, blue: 0.09).opacity(0.86)), style: FillStyle(eoFill: true))
            let pulse = 0.55 + 0.45 * sin(wall * 6)
            g.stroke(Path(ellipseIn: ellipse(CGFloat(ring))), with: .color(Color(red: 1, green: 0.42, blue: 0.12).opacity(0.5 + 0.4 * pulse)), lineWidth: (5 + 3 * pulse) * unit)
            g.stroke(Path(ellipseIn: ellipse(CGFloat(ring), grow: 6)), with: .color(Color(red: 1, green: 0.78, blue: 0.3).opacity(0.25 * pulse)), lineWidth: 3 * unit)
        }
    }

    // Before the fight: everyone at their start, idle, with value and tier.
    private func drawLineup(_ g: inout GraphicsContext) {
        let n = entries.count
        for (i, e) in entries.enumerated() {
            let a = -Double.pi / 2 + 2 * .pi * Double(i) / Double(max(1, n))
            let foot = p(cos(a) * 0.62, sin(a) * 0.62)
            let h = Self.spriteHeight(tier: e.tier) * unit
            let spec = MonsterVisualSpec.find(e.species) ?? MonsterVisualSpec(id: e.species)
            let idx = spec.frame(time: wall + Double(i) * 0.37, attackAge: nil, castAge: nil, hurtAge: nil)
            drawSprite(&g, e.species, idx, death: false, foot: foot, height: h, mirrored: cos(a) < 0)
            let look = looks[e.id]
            label(&g, "\(look?.name ?? e.name) · \(e.power)", at: CGPoint(x: foot.x, y: foot.y - h * 0.98), tint: look?.tint ?? .gray, size: 15)
            label(&g, "\(MonsterBrawl.tierNames[e.tier]) · \(look?.monster ?? "")", at: CGPoint(x: foot.x, y: foot.y + 16 * unit), tint: .black.opacity(0.55), size: 12)
        }
    }

    private func drawSprite(_ g: inout GraphicsContext, _ species: String, _ index: Int, death: Bool, foot: CGPoint, height h: CGFloat, mirrored: Bool,
                            opacity: Double = 1, flash: Double = 0, rotation: Double = 0, shadow: Bool = true) {
        guard let img = MeadowMonsterFrames.image(species, index: index, death: death) else { return }
        // Motion frames 384×256 with the foot at (178.5, 240); death frames 512×320 share the foot's left edge.
        let w = death ? h * 2 : h * 1.5, hh = death ? h * 1.25 : h
        let footX = 178.5 / 256 * h, footY = 240.0 / 256 * h
        if shadow {
            g.fill(Path(ellipseIn: CGRect(x: foot.x - h * 0.32, y: foot.y - h * 0.07, width: h * 0.64, height: h * 0.16)), with: .color(.black.opacity(0.26 * opacity)))
        }
        var c = g
        c.opacity = opacity
        c.translateBy(x: foot.x, y: foot.y)
        if rotation != 0 { c.translateBy(x: 0, y: -h * 0.45); c.rotate(by: .radians(rotation)); c.translateBy(x: 0, y: h * 0.45) }
        if mirrored { c.scaleBy(x: -1, y: 1) }
        let rect = CGRect(x: -footX, y: -footY - (death ? (hh - h) : 0), width: w, height: hh)
        let image = Image(uiImage: img).interpolation(.none)
        c.draw(image, in: rect)
        if flash > 0.01 {
            c.drawLayer { l in
                l.addFilter(.colorMultiply(.white))
                l.addFilter(.brightness(0.85 * flash))
                l.opacity = flash
                l.draw(image, in: rect)
            }
        }
    }

    private func drawFighter(_ g: inout GraphicsContext, _ fight: MonsterBrawl, _ i: Int, _ s: MonsterBrawl.Snap, _ ft: Double) {
        let f = fight.fighters[i]
        let spec = MonsterVisualSpec.find(f.species) ?? MonsterVisualSpec(id: f.species)
        let h = Self.spriteHeight(tier: f.tier) * unit * (s.giant ? 1.45 : 1)
        let foot = p(s.x, s.y)
        let mirrored = s.facing > 0
        if let out = fight.outAt[i], ft >= out {
            let age = ft - out
            if fight.outReason[i] == .knockedOut {
                guard age < MonsterVisualSpec.deathDuration else { return }
                drawSprite(&g, f.species, MonsterVisualSpec.deathFrame(age), death: true, foot: foot, height: h, mirrored: mirrored)
            } else {
                guard age < 1.2 else { return }
                let k = age / 1.2
                let lift = CGFloat(sin(min(1, k * 1.4) * .pi)) * 90 * unit + CGFloat(k * k) * 260 * unit
                let hurtIdx = 48 + min(7, Int(age * 20) % 8)
                drawSprite(&g, f.species, hurtIdx, death: false, foot: CGPoint(x: foot.x, y: foot.y - lift), height: h * CGFloat(1 - 0.45 * k), mirrored: mirrored,
                           opacity: 1 - k * k, flash: 0.4, rotation: Double(s.x >= 0 ? 1 : -1) * age * 7, shadow: false)
            }
            return
        }
        let attack = BrawlRun.last(attackTimes[i], before: ft).map { ft - $0 }
        let hurt = BrawlRun.last(hurtTimes[i], before: ft).map { ft - $0 }
        let idx = spec.frame(time: ft + Double(i) * 0.41, attackAge: attack, castAge: nil, hurtAge: hurt)
        let flash = hurt.map { $0 < 0.14 ? 1 - $0 / 0.14 : 0 } ?? 0
        // Buff auras.
        if s.power { g.fill(Path(ellipseIn: CGRect(x: foot.x - h * 0.42, y: foot.y - h * 0.12, width: h * 0.84, height: h * 0.24)), with: .color(.red.opacity(0.28 + 0.12 * sin(wall * 9)))) }
        if s.haste { g.stroke(Path(ellipseIn: CGRect(x: foot.x - h * 0.4, y: foot.y - h * 0.11, width: h * 0.8, height: h * 0.22)), with: .color(.cyan.opacity(0.7)), lineWidth: 2.5 * unit) }
        drawSprite(&g, f.species, idx, death: false, foot: foot, height: h, mirrored: mirrored, flash: flash)
        if s.shield > 0.5 {
            g.stroke(Path(ellipseIn: CGRect(x: foot.x - h * 0.5, y: foot.y - h * 0.95, width: h, height: h)), with: .color(Color(red: 0.45, green: 0.75, blue: 1).opacity(0.55 + 0.2 * sin(wall * 5))), lineWidth: 3 * unit)
        }
    }

    private func drawTag(_ g: inout GraphicsContext, _ fight: MonsterBrawl, _ i: Int, _ s: MonsterBrawl.Snap, _ ft: Double) {
        let f = fight.fighters[i]
        let h = Self.spriteHeight(tier: f.tier) * unit * (s.giant ? 1.45 : 1)
        let foot = p(s.x, s.y)
        let look = looks[f.id]
        let top = foot.y - h * 0.98
        var buffs = ""
        if s.power { buffs += "🔥" }
        if s.giant { buffs += "⬆︎" }
        if s.haste { buffs += "💨" }
        label(&g, (look?.name ?? f.name) + buffs, at: CGPoint(x: foot.x, y: top), tint: look?.tint ?? .gray, size: 14)
        let w = 66 * unit, bh = 7 * unit
        let bar = CGRect(x: foot.x - w / 2, y: top + 12 * unit, width: w, height: bh)
        g.fill(Path(roundedRect: bar, cornerRadius: bh / 2), with: .color(.black.opacity(0.55)))
        let ratio = max(0, min(1, s.hp / f.maxHP))
        let col = ratio > 0.5 ? Color(red: 0.36, green: 0.86, blue: 0.42) : ratio > 0.25 ? Color(red: 1, green: 0.78, blue: 0.2) : Color(red: 1, green: 0.32, blue: 0.28)
        g.fill(Path(roundedRect: CGRect(x: bar.minX + unit, y: bar.minY + unit, width: max(0, (w - 2 * unit) * ratio), height: bh - 2 * unit), cornerRadius: bh / 2), with: .color(col))
        if s.shield > 0.5 {
            let sw = min(w - 2 * unit, (w - 2 * unit) * s.shield / f.maxHP)
            g.fill(Path(roundedRect: CGRect(x: bar.minX + unit, y: bar.maxY + 1.5 * unit, width: sw, height: 3 * unit), cornerRadius: 1.5 * unit), with: .color(Color(red: 0.45, green: 0.75, blue: 1)))
        }
    }

    private func label(_ g: inout GraphicsContext, _ text: String, at center: CGPoint, tint: Color, size: CGFloat) {
        let resolved = g.resolve(Text(text).font(.system(size: size * unit, weight: .heavy, design: .rounded)).foregroundColor(.white))
        let sz = resolved.measure(in: CGSize(width: 400 * unit, height: 60 * unit))
        let box = CGRect(x: center.x - sz.width / 2 - 7 * unit, y: center.y - sz.height / 2 - 2 * unit, width: sz.width + 14 * unit, height: sz.height + 4 * unit)
        g.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(tint.opacity(0.92)))
        g.stroke(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(.white.opacity(0.85)), lineWidth: 1.2 * unit)
        g.draw(resolved, at: center)
    }

    private static func itemLook(_ k: BrawlItemKind) -> (symbol: String, color: Color) {
        switch k {
        case .power: ("flame.fill", Color(red: 0.92, green: 0.28, blue: 0.22))
        case .shield: ("shield.fill", Color(red: 0.22, green: 0.52, blue: 0.95))
        case .heal: ("cross.fill", Color(red: 0.24, green: 0.72, blue: 0.36))
        case .giant: ("arrow.up.left.and.arrow.down.right", Color(red: 0.62, green: 0.36, blue: 0.9))
        case .haste: ("wind", Color(red: 0.16, green: 0.7, blue: 0.8))
        case .bomb: ("burst.fill", Color(red: 0.2, green: 0.2, blue: 0.24))
        }
    }
    private func drawItems(_ g: inout GraphicsContext, _ fight: MonsterBrawl) {
        for it in fight.items where it.spawn <= t && (it.gone ?? .infinity) > t {
            let age = t - it.spawn
            let pop = min(1, age / 0.3)
            let c = p(it.x, it.y)
            let bob = CGFloat(sin(wall * 4 + Double(it.id))) * 5 * unit
            let r = 18 * unit * CGFloat(0.4 + 0.6 * pop)
            let look = Self.itemLook(it.kind)
            g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.3, width: r * 2, height: r * 0.6)), with: .color(.black.opacity(0.22)))
            let ball = CGRect(x: c.x - r, y: c.y - r * 2.2 + bob, width: r * 2, height: r * 2)
            g.fill(Path(ellipseIn: ball.insetBy(dx: -5 * unit, dy: -5 * unit)), with: .color(look.color.opacity(0.25 + 0.15 * sin(wall * 6))))
            g.fill(Path(ellipseIn: ball), with: .color(look.color))
            g.stroke(Path(ellipseIn: ball), with: .color(.white), lineWidth: 2 * unit)
            var sym = g.resolve(Image(systemName: look.symbol))
            sym.shading = .color(.white)
            g.draw(sym, in: ball.insetBy(dx: r * 0.42, dy: r * 0.42))
        }
    }

    private func drawWarnings(_ g: inout GraphicsContext, _ fight: MonsterBrawl) {
        for e in fight.events where e.time <= t && e.time > t - 1.4 {
            guard case let .meteorWarning(x, y) = e.kind else { continue }
            let k = min(1, (t - e.time) / 1.3)
            let c = p(x, y)
            let rx = 0.24 * Self.rx * unit, ry = 0.24 * Self.ry * unit
            let zone = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
            g.fill(Path(ellipseIn: zone), with: .color(.red.opacity(0.12 + 0.18 * k)))
            g.stroke(Path(ellipseIn: zone), with: .color(.red.opacity(0.6 + 0.4 * sin(wall * 14))), lineWidth: 3 * unit)
            g.fill(Path(ellipseIn: zone.insetBy(dx: rx * (1 - k), dy: ry * (1 - k))), with: .color(.orange.opacity(0.22)))
            if k > 0.6 {
                let fall = CGFloat((k - 0.6) / 0.4)
                let rock = CGPoint(x: c.x + (1 - fall) * 160 * unit, y: c.y - (1 - fall) * 520 * unit)
                g.fill(Path(ellipseIn: CGRect(x: rock.x - 22 * unit, y: rock.y - 22 * unit, width: 44 * unit, height: 44 * unit)),
                       with: .radialGradient(Gradient(colors: [.yellow, .orange, Color(red: 0.6, green: 0.15, blue: 0.05)]), center: rock, startRadius: 0, endRadius: 24 * unit))
                var trail = Path(); trail.move(to: rock); trail.addLine(to: CGPoint(x: rock.x + 90 * unit, y: rock.y - 260 * unit))
                g.stroke(trail, with: .linearGradient(Gradient(colors: [.orange.opacity(0.9), .clear]), startPoint: rock, endPoint: CGPoint(x: rock.x + 90 * unit, y: rock.y - 260 * unit)), lineWidth: 16 * unit)
            }
        }
    }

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

    private func floating(_ g: inout GraphicsContext, _ text: String, at c: CGPoint, age: Double, color: Color, size: CGFloat) {
        let k = age / 1.0
        let font = Font.system(size: size * unit * CGFloat(age < 0.12 ? 0.7 + age * 2.5 : 1), weight: .black, design: .rounded)
        let resolved = g.resolve(Text(text).font(font).foregroundColor(color))
        let shade = g.resolve(Text(text).font(font).foregroundColor(.black.opacity(0.6)))
        var c2 = g
        c2.opacity = 1 - max(0, k - 0.6) / 0.4
        c2.draw(shade, at: CGPoint(x: c.x + 2 * unit, y: c.y - CGFloat(k) * 46 * unit + 2 * unit))
        c2.draw(resolved, at: CGPoint(x: c.x, y: c.y - CGFloat(k) * 46 * unit))
    }

    private func drawEffects(_ g: inout GraphicsContext, _ fight: MonsterBrawl, _ snaps: [MonsterBrawl.Snap], _ ft: Double) {
        func chest(_ i: Int) -> CGPoint {
            let h = Self.spriteHeight(tier: fight.fighters[i].tier) * unit * (snaps[i].giant ? 1.45 : 1)
            let foot = p(snaps[i].x, snaps[i].y)
            return CGPoint(x: foot.x, y: foot.y - h * 0.45)
        }
        let px = 1.7 * unit
        // Scan back from the newest event while it is recent.
        var k = fight.events.count - 1
        while k >= 0, fight.events[k].time > ft { k -= 1 }
        while k >= 0, fight.events[k].time > ft - 2.2 {
            let e = fight.events[k]; k -= 1
            let age = ft - e.time
            switch e.kind {
            case let .hit(a, tg, dmg, crit):
                let dir: CGFloat = snaps[tg].x >= snaps[a].x ? 1 : -1
                fx(&g, crit ? "impacts_crit_hit_3" : "impacts_hit_spark_10", age: age, at: chest(tg), scale: px, direction: dir)
                if age < 1 { floating(&g, crit ? "暴击 -\(dmg)" : "-\(dmg)", at: CGPoint(x: chest(tg).x, y: chest(tg).y - 40 * unit), age: age, color: crit ? .yellow : .white, size: crit ? 30 : 22) }
            case let .dodge(_, tg):
                if age < 1 { floating(&g, "闪避", at: CGPoint(x: chest(tg).x, y: chest(tg).y - 40 * unit), age: age, color: Color(red: 0.7, green: 0.95, blue: 1), size: 20) }
            case let .itemPicked(item, by):
                let it = fight.items[item]
                fx(&g, it.kind == .bomb ? "impacts_heavy_landing_34" : "collectGold", age: age, at: p(snaps[by].x, snaps[by].y), scale: px)
                if age < 1.2 { floating(&g, it.kind.title + "!", at: CGPoint(x: chest(by).x, y: chest(by).y - 64 * unit), age: age / 1.2, color: Self.itemLook(it.kind).color, size: 24) }
            case let .bomb(_, x, y):
                fx(&g, "bomb_firework_blast", age: age, at: p(x, y), scale: px * 1.25)
            case let .meteor(x, y):
                fx(&g, "explosions_plasma_blast", age: age, at: CGPoint(x: p(x, y).x, y: p(x, y).y - 30 * unit), scale: px * 1.3)
                if age < 0.3 { g.fill(Path(CGRect(x: 0, y: 0, width: 1280 * unit, height: 720 * unit)), with: .color(.white.opacity(0.18 * (1 - age / 0.3)))) }
            case let .ringOut(i, _, _):
                if age < 1.4 {
                    let at = p(fight.frame(at: e.time)[i].x, fight.frame(at: e.time)[i].y)
                    floating(&g, "出界！", at: CGPoint(x: at.x, y: at.y - 90 * unit), age: age / 1.4, color: Color(red: 1, green: 0.55, blue: 0.15), size: 36)
                }
            case let .knockedOut(i):
                if age < 1.4 { floating(&g, "倒下！", at: CGPoint(x: p(snaps[i].x, snaps[i].y).x, y: p(snaps[i].x, snaps[i].y).y - 90 * unit), age: age / 1.4, color: Color(red: 1, green: 0.3, blue: 0.3), size: 34) }
            case .shrinkStarts, .itemSpawn, .meteorWarning:
                break
            }
        }
    }
}

// MARK: HUD (roster, countdown, results)

private struct BrawlHUD: View {
    @ObservedObject var model: MiniGameModel
    @ObservedObject var run: BrawlRun
    let unit: CGFloat
    var body: some View {
        ZStack {
            roster.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.top, 70 * unit).padding(.trailing, 18 * unit)
            if run.started, !run.done, run.clock < 0.6 { countdown }
            if run.started, !run.done, run.clock > MonsterBrawl.shrinkStart - 2.5, run.clock < MonsterBrawl.shrinkStart + 1.5 {
                pill("场地开始崩塌！", color: Color(red: 0.9, green: 0.32, blue: 0.12)).frame(maxHeight: .infinity, alignment: .top).padding(.top, 74 * unit)
            }
            if run.done { results }
        }
        .allowsHitTesting(false)
    }
    private var countdown: some View {
        let n = Int(ceil(-run.clock))
        return Text(n > 0 ? "\(n)" : "开战！")
            .font(.system(size: 120 * unit, weight: .black, design: .rounded))
            .foregroundStyle(LinearGradient(colors: [MiniGamePalette.goldBright, MiniGamePalette.goldDeep], startPoint: .top, endPoint: .bottom))
            .shadow(color: .black.opacity(0.5), radius: 8 * unit, y: 4 * unit)
            .id(n).transition(.scale.combined(with: .opacity))
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: n)
    }
    private func pill(_ text: String, color: Color) -> some View {
        Text(text).font(.system(size: 24 * unit, weight: .heavy, design: .rounded)).foregroundStyle(.white)
            .padding(.horizontal, 18 * unit).padding(.vertical, 7 * unit).background(Capsule().fill(color.opacity(0.92)))
            .overlay(Capsule().stroke(.white, lineWidth: 1.5 * unit))
    }
    private var roster: some View {
        VStack(alignment: .leading, spacing: 5 * unit) {
            if run.started {
                Text(run.done ? "最终排名" : "存活 \(run.aliveCount(at: run.clock))/\(run.entries.count)")
                    .font(.system(size: 17 * unit, weight: .heavy, design: .rounded)).foregroundStyle(MiniGamePalette.ink)
            }
            ForEach(run.entries) { e in
                let placing = run.shownPlacing(of: e.id, at: run.clock)
                HStack(spacing: 7 * unit) {
                    MiniGameFace(student: model.student(e.id), size: 28 * unit, tint: model.studentTint(e.id))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.name(e.id)).font(.system(size: 14 * unit, weight: .heavy, design: .rounded))
                        Text("\(MiniGameModel.monsterName(e.species)) · \(e.power)").font(.system(size: 11 * unit, weight: .bold, design: .rounded)).foregroundStyle(MiniGamePalette.ink.opacity(0.7))
                    }
                    Spacer(minLength: 4 * unit)
                    if let placing { Text("第\(placing)").font(.system(size: 14 * unit, weight: .black, design: .rounded)).foregroundStyle(placing == 1 ? MiniGamePalette.goldDeep : MiniGamePalette.ink.opacity(0.6)) }
                }
                .foregroundStyle(MiniGamePalette.ink)
                .opacity(placing != nil && !run.done ? 0.5 : 1)
            }
        }
        .frame(width: 200 * unit)
        .padding(10 * unit)
        .background(RoundedRectangle(cornerRadius: 14 * unit).fill(.white.opacity(0.82)))
        .opacity(run.done ? 0 : 1)
    }
    private var results: some View {
        let ids = run.rankingIDs
        return VStack(spacing: 8 * unit) {
            Text("大乱斗结果").font(.system(size: 34 * unit, weight: .black, design: .rounded)).foregroundStyle(MiniGamePalette.ink)
            ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                let e = run.entries.first { $0.id == id }
                let item = run.prizes[id]
                let def = item.flatMap { try? run.catalog.item($0) }
                let rarity = item.map { ItemRarity.of($0, item: def) } ?? .common
                HStack(spacing: 10 * unit) {
                    Text(["🥇", "🥈", "🥉"].indices.contains(i) ? ["🥇", "🥈", "🥉"][i] : "\(i + 1)")
                        .font(.system(size: (i < 3 ? 28 : 20) * unit, weight: .black, design: .rounded)).frame(width: 40 * unit)
                    MiniGameFace(student: model.student(id), size: 38 * unit, tint: model.studentTint(id))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.name(id)).font(.system(size: 18 * unit, weight: .heavy, design: .rounded))
                        Text(e.map { MiniGameModel.monsterName($0.species) } ?? "").font(.system(size: 12 * unit, weight: .bold, design: .rounded)).opacity(0.65)
                    }.frame(width: 140 * unit, alignment: .leading)
                    if let item {
                        Image(uiImage: MeadowItemIcon.image(item, item: def)).resizable().interpolation(.none).frame(width: 36 * unit, height: 36 * unit)
                        Text(def?.name ?? item).font(.system(size: 16 * unit, weight: .heavy, design: .rounded)).foregroundStyle(Color(uiColor: rarity.inkColor))
                    }
                    Spacer(minLength: 0)
                    Text("+\(MonsterBrawl.prizeCoins(rank: i + 1)) 金币").font(.system(size: 14 * unit, weight: .bold, design: .rounded)).foregroundStyle(MiniGamePalette.goldDeep)
                }
                .foregroundStyle(MiniGamePalette.ink)
                .padding(.horizontal, 12 * unit).padding(.vertical, 5 * unit)
                .background(RoundedRectangle(cornerRadius: 12 * unit).fill(Color(uiColor: rarity.surfaceTint).opacity(0.9)))
                .overlay(RoundedRectangle(cornerRadius: 12 * unit).stroke(Color(uiColor: rarity.badgeColor).opacity(0.7), lineWidth: 1.5 * unit))
            }
        }
        .frame(width: 600 * unit)
        .padding(22 * unit)
        .background(RoundedRectangle(cornerRadius: 26 * unit).fill(.white.opacity(0.93)))
        .shadow(color: .black.opacity(0.3), radius: 18 * unit, y: 8 * unit)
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
