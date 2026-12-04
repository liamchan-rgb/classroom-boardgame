import SwiftUI
import UIKit
import ClassroomProbeCore

// MARK: - Rendered page

/// Which slide element (or which of its paragraphs) a moving layer holds.
struct DeckLayerKey: Hashable {
    var element: Int
    var paragraphs: ClosedRange<Int>?
}
/// One animated part of a slide, cropped to its box (page pixels).
struct DeckLayer {
    var key: DeckLayerKey
    var image: UIImage
    var frame: CGRect
}
/// Drawing order: still runs are full-page pictures, layers sit between them at their own depth.
enum DeckPiece {
    case still(UIImage)
    case layer(Int)
}
struct DeckStep {
    var layer: Int
    var effect: SlideEffect
}
/// A slide ready for the screen: its pictures plus the build (effects on entry, then per click).
struct DeckPage {
    var size: CGSize
    var background: UIColor
    var pieces: [DeckPiece]
    var layers: [DeckLayer]
    var entry: [DeckStep]
    var clicks: [[DeckStep]]
    var transition: PageTransitionEffect?

    /// How every layer looks with nothing played (`clicks` nil) or after the entry effects and `clicks` clicks.
    func looks(after clicks: Int?) -> [DeckLook] {
        var looks = layers.indices.map { index -> DeckLook in
            // A layer whose first effect brings it in starts hidden, the way that effect hides it.
            guard let first = (entry + self.clicks.flatMap { $0 }).first(where: { $0.layer == index && $0.effect.kind != .emphasis }) else { return .visible }
            return first.effect.kind == .entrance ? hidden(first) : .visible
        }
        guard let clicks else { return looks }
        for step in entry + self.clicks.prefix(clicks).flatMap({ $0 }) {
            switch step.effect.kind {
            case .entrance: looks[step.layer].rest(DeckLook.visible)
            case .exit: looks[step.layer].rest(hidden(step))
            case .emphasis: looks[step.layer].settle(step.effect, page: size)
            }
        }
        return looks
    }
    /// The look an entrance starts from / an exit ends at (page pixels for offsets).
    func hidden(_ step: DeckStep) -> DeckLook {
        let frame = layers[step.layer].frame, effect = step.effect
        var look = DeckLook.visible
        switch effect.style {
        case "fly":
            switch effect.direction {
            case "left": look.dx = -frame.maxX - 8
            case "right": look.dx = size.width - frame.minX + 8
            case "top": look.dy = -frame.maxY - 8
            default: look.dy = size.height - frame.minY + 8
            }
        case "bounce": look.dy = -frame.maxY - 8
        case "float": look.opacity = 0; look.dy = (effect.direction == "top" ? -1 : 1) * size.height * 0.08
        case "zoom": look.opacity = 0; look.scale = 0.2
        case "wipe", "split", "blinds", "iris", "box", "diamond", "plus", "wheel":
            look.reveal = 0; look.mask = effect.style; look.edge = effect.direction
        case "swivel": look.opacity = 0; look.sx = 0.01
        case "flip": look.opacity = 0; look.sy = 0.01
        case "growTurn": look.opacity = 0; look.scale = 0.1; look.turn = -90
        case "pinwheel": look.opacity = 0; look.scale = 0.05; look.turn = -720
        case "spinner": look.opacity = 0; look.scale = 0.4; look.turn = -360
        case "revolve": look.opacity = 0; look.scale = 0.6; look.turn = -180; look.dy = frame.height * 0.3
        default: look.opacity = 0
        }
        return look
    }
}

struct DeckLook: Equatable {
    var opacity: Double = 1
    var dx: CGFloat = 0
    var dy: CGFloat = 0
    var scale: CGFloat = 1
    /// Swivel / flip squash (1 = normal).
    var sx: CGFloat = 1
    var sy: CGFloat = 1
    /// Rotation an entrance spins out of (degrees).
    var turn: Double = 0
    /// Share of the box uncovered by a reveal mask (`mask`: wipe, split, blinds, iris, box, diamond, plus, wheel).
    var reveal: CGFloat = 1
    var mask = ""
    var edge = "left"
    // Emphasis. Pulse, teeter and blink come and go; the rest stays until the page is left.
    var pulse: CGFloat = 1
    var teeter: Double = 0
    var blink: Double = 1
    var rotation: Double = 0
    var growX: CGFloat = 1
    var growY: CGFloat = 1
    var fade: Double = 1
    /// Where motion paths have moved the layer so far (page pixels), and the path playing now.
    var moved: CGSize = .zero
    var path: [CGPoint] = []
    var pathProgress: CGFloat = 0
    static let visible = DeckLook()
    /// The resting part only, so emphasis leftovers do not count as a difference.
    func sameRest(_ other: DeckLook) -> Bool {
        opacity == other.opacity && dx == other.dx && dy == other.dy && scale == other.scale && reveal == other.reveal
            && sx == other.sx && sy == other.sy && turn == other.turn && mask == other.mask
    }
    /// Takes the entrance / exit part of `other`, keeping emphasis.
    mutating func rest(_ other: DeckLook) {
        opacity = other.opacity; dx = other.dx; dy = other.dy; scale = other.scale; sx = other.sx; sy = other.sy
        turn = other.turn; reveal = other.reveal
        if !other.mask.isEmpty { mask = other.mask; edge = other.edge }
    }
    /// The state an emphasis leaves behind (grow, spin, transparency and motion paths stay; auto-reversed ones do not).
    mutating func settle(_ effect: SlideEffect, page: CGSize) {
        guard !effect.autoReverse else { return }
        let runs = effect.repeats.isFinite ? max(1, effect.repeats) : 1
        switch effect.style {
        case "spin": rotation += effect.turn * runs
        case "grow": growX *= CGFloat(effect.scaleX); growY *= CGFloat(effect.scaleY)
        case "fade": fade = effect.opacity
        case "path":
            if let last = effect.motion.last { moved.width += CGFloat(last.x) * page.width; moved.height += CGFloat(last.y) * page.height }
            path = []; pathProgress = 0
        default: break
        }
    }
}

/// Uncovers a box: wipe from an edge, split from / to the middle, blinds, iris (circle), box, diamond, plus, wheel.
/// `edge` is the side (wipe), "in"/"out" (shapes), or "in-vertical"… (split), "horizontal"/"vertical" (blinds).
struct DeckRevealMask: Shape {
    var kind: String
    var edge: String
    var reveal: CGFloat
    var animatableData: CGFloat {
        get { reveal }
        set { reveal = newValue }
    }
    func path(in r: CGRect) -> Path {
        let p = max(0, min(1, reveal))
        let everything = Path(r.insetBy(dx: -r.width, dy: -r.height))
        if p >= 0.999 || kind.isEmpty { return everything }
        var path = Path()
        let closing = edge.hasPrefix("in")
        switch kind {
        case "wipe":
            switch edge {
            case "right": path.addRect(CGRect(x: r.maxX - r.width * p, y: r.minY - r.height, width: r.width * p + r.width, height: r.height * 3))
            case "top": path.addRect(CGRect(x: r.minX - r.width, y: r.minY - r.height, width: r.width * 3, height: r.height + r.height * p))
            case "bottom": path.addRect(CGRect(x: r.minX - r.width, y: r.maxY - r.height * p, width: r.width * 3, height: r.height * p + r.height))
            default: path.addRect(CGRect(x: r.minX - r.width, y: r.minY - r.height, width: r.width + r.width * p, height: r.height * 3))
            }
        case "split":
            let vertical = !edge.contains("horizontal")
            if closing {
                // Two doors closing in from the sides.
                if vertical {
                    path.addRect(CGRect(x: r.minX - r.width, y: r.minY - r.height, width: r.width + r.width * p / 2, height: r.height * 3))
                    path.addRect(CGRect(x: r.maxX - r.width * p / 2, y: r.minY - r.height, width: r.width + r.width * p / 2, height: r.height * 3))
                } else {
                    path.addRect(CGRect(x: r.minX - r.width, y: r.minY - r.height, width: r.width * 3, height: r.height + r.height * p / 2))
                    path.addRect(CGRect(x: r.minX - r.width, y: r.maxY - r.height * p / 2, width: r.width * 3, height: r.height + r.height * p / 2))
                }
            } else if vertical {
                path.addRect(CGRect(x: r.midX - r.width * p / 2, y: r.minY - r.height, width: r.width * p, height: r.height * 3))
            } else {
                path.addRect(CGRect(x: r.minX - r.width, y: r.midY - r.height * p / 2, width: r.width * 3, height: r.height * p))
            }
        case "blinds":
            let slats = 6
            for i in 0..<slats {
                if edge == "vertical" {
                    let w = r.width / CGFloat(slats)
                    path.addRect(CGRect(x: r.minX + CGFloat(i) * w, y: r.minY - r.height, width: w * p, height: r.height * 3))
                } else {
                    let h = r.height / CGFloat(slats)
                    path.addRect(CGRect(x: r.minX - r.width, y: r.minY + CGFloat(i) * h, width: r.width * 3, height: h * p))
                }
            }
        case "wheel":
            let c = CGPoint(x: r.midX, y: r.midY), radius = hypot(r.width, r.height)
            path.move(to: c)
            path.addArc(center: c, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * Double(p)), clockwise: false)
            path.closeSubpath()
        default:
            // Shapes growing from the middle (out) or closing in from the edges (in).
            let k = closing ? 1 - p : p
            let c = CGPoint(x: r.midX, y: r.midY)
            var shape = Path()
            switch kind {
            case "iris":
                let radius = hypot(r.width, r.height) / 2 * k
                shape.addEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            case "diamond":
                let w = r.width * k, h = r.height * k
                shape.move(to: CGPoint(x: c.x, y: c.y - h)); shape.addLine(to: CGPoint(x: c.x + w, y: c.y))
                shape.addLine(to: CGPoint(x: c.x, y: c.y + h)); shape.addLine(to: CGPoint(x: c.x - w, y: c.y)); shape.closeSubpath()
            case "plus":
                shape.addRect(CGRect(x: c.x - r.width * k / 2, y: r.minY - r.height, width: r.width * k, height: r.height * 3))
                shape.addRect(CGRect(x: r.minX - r.width, y: c.y - r.height * k / 2, width: r.width * 3, height: r.height * k))
            default:
                shape.addRect(CGRect(x: c.x - r.width * k / 2, y: c.y - r.height * k / 2, width: r.width * k, height: r.height * k))
            }
            if closing { path = everything; path.addPath(shape) } else { path = shape }
        }
        return path
    }
}

/// Moves a layer along a motion path as `progress` goes 0 → 1.
struct DeckPathOffset: GeometryEffect {
    var points: [CGPoint]
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        guard points.count >= 2 else { return ProjectionTransform(CGAffineTransform(translationX: points.first?.x ?? 0, y: points.first?.y ?? 0)) }
        // Even speed along the path.
        var lengths: [CGFloat] = [0]
        for i in 1..<points.count { lengths.append(lengths[i - 1] + hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)) }
        let target = max(0, min(1, progress)) * (lengths.last ?? 0)
        var i = 1
        while i < points.count - 1 && lengths[i] < target { i += 1 }
        let span = max(0.0001, lengths[i] - lengths[i - 1]), t = (target - lengths[i - 1]) / span
        let x = points[i - 1].x + (points[i].x - points[i - 1].x) * t, y = points[i - 1].y + (points[i].y - points[i - 1].y) * t
        return ProjectionTransform(CGAffineTransform(translationX: x, y: y))
    }
}

// MARK: - Animated page view

/// Plays one slide: entry effects when it appears, then one click group each time the teacher steps forward.
/// The TV and the teacher's preview each run their own copy from the same published step.
struct DeckPageView: View {
    @ObservedObject var model: PublicDisplayModel
    let page: DeckPage
    /// Drawn at this step and never animated (the page sliding away during a transition).
    var frozenStep: Int? = nil
    @State private var looks: [DeckLook] = []
    @State private var shownStep = -1
    /// Bumped on every step change, so delayed parts of an effect from an earlier step do not land late.
    @State private var generation = 0

    var body: some View {
        GeometryReader { g in
            let k = min(g.size.width / page.size.width, g.size.height / page.size.height)
            ZStack(alignment: .topLeading) {
                Color(page.background)
                ForEach(page.pieces.indices, id: \.self) { index in
                    switch page.pieces[index] {
                    case .still(let image):
                        Image(uiImage: image).resizable().frame(width: page.size.width * k, height: page.size.height * k)
                    case .layer(let layer):
                        layerView(layer, k: k)
                    }
                }
            }
            .frame(width: page.size.width * k, height: page.size.height * k, alignment: .topLeading)
            .clipped()
            .position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .onAppear { enter() }
        .onChange(of: model.buildStep) { _, step in advance(to: step) }
    }

    @ViewBuilder private func layerView(_ index: Int, k: CGFloat) -> some View {
        let layer = page.layers[index], look = looks.indices.contains(index) ? looks[index] : .visible
        Image(uiImage: layer.image).resizable()
            .frame(width: layer.frame.width * k, height: layer.frame.height * k)
            .mask { DeckRevealMask(kind: look.mask, edge: look.edge, reveal: look.reveal).fill(style: FillStyle(eoFill: true)) }
            .scaleEffect(x: look.sx * look.growX, y: look.sy * look.growY)
            .scaleEffect(look.scale * look.pulse)
            .rotationEffect(.degrees(look.rotation + look.turn + look.teeter))
            .opacity(look.opacity * look.fade * look.blink)
            .modifier(DeckPathOffset(points: look.path.map { CGPoint(x: $0.x * k, y: $0.y * k) }, progress: look.pathProgress))
            .offset(x: (layer.frame.minX + look.dx + look.moved.width) * k, y: (layer.frame.minY + look.dy + look.moved.height) * k)
    }

    /// A page that just arrived plays its entry effects; one shown again later (tab switch) is drawn as it stands.
    private func enter() {
        if let frozenStep { looks = page.looks(after: frozenStep); shownStep = frozenStep; return }
        let fresh = Date().timeIntervalSince(model.entryStarted) < 2 && model.buildStep == 0
        shownStep = model.buildStep
        if fresh {
            looks = page.looks(after: nil)
            DispatchQueue.main.async { play(page.entry) }
        } else { looks = page.looks(after: model.buildStep) }
    }
    private func advance(to step: Int) {
        guard frozenStep == nil else { return }
        defer { shownStep = step }
        generation += 1
        if step == shownStep + 1, page.clicks.indices.contains(shownStep) {
            // Anything still playing from the last click jumps to where it ends first.
            var still = Transaction(); still.disablesAnimations = true
            withTransaction(still) { looks = page.looks(after: shownStep) }
            play(page.clicks[shownStep]); return
        }
        // Stepping back (or a jump) undoes without animation, like PowerPoint.
        var still = Transaction(); still.disablesAnimations = true
        withTransaction(still) { looks = page.looks(after: step) }
    }
    private func play(_ steps: [DeckStep]) {
        guard !steps.isEmpty else { return }
        if looks.count != page.layers.count { looks = page.looks(after: nil) }
        var needsReset: [Int: DeckLook] = [:]
        for step in steps where step.effect.kind == .entrance {
            let start = page.hidden(step)
            if !looks[step.layer].sameRest(start) { needsReset[step.layer] = start }
        }
        // An entrance after an exit of another kind first jumps to its own starting look, then animates.
        if !needsReset.isEmpty {
            var still = Transaction(); still.disablesAnimations = true
            withTransaction(still) { for (layer, look) in needsReset { looks[layer].rest(look); looks[layer].mask = look.mask; looks[layer].edge = look.edge } }
            DispatchQueue.main.async { run(steps) }
        } else { run(steps) }
    }
    /// Runs `body` after `delay` seconds unless the page has moved on since.
    private func later(_ delay: Double, _ body: @escaping () -> Void) {
        let token = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay)) { if token == generation { body() } }
    }
    private func run(_ steps: [DeckStep]) {
        for step in steps {
            let effect = step.effect, layer = step.layer, d = max(0.001, effect.duration)
            guard looks.indices.contains(layer) else { continue }
            let runs = effect.repeats.isFinite ? max(1, effect.repeats) : 3
            switch effect.kind {
            case .entrance, .exit:
                let target = effect.kind == .entrance ? DeckLook.visible : page.hidden(step)
                if effect.kind == .exit, !target.mask.isEmpty {
                    var still = Transaction(); still.disablesAnimations = true
                    withTransaction(still) { looks[layer].mask = target.mask; looks[layer].edge = target.edge }
                }
                let curve: Animation
                switch effect.style {
                case "bounce": curve = .spring(response: max(0.35, d * 0.7), dampingFraction: 0.42)
                case "fly", "float", "zoom", "growTurn", "pinwheel", "spinner", "revolve":
                    curve = effect.kind == .entrance ? .easeOut(duration: d) : .easeIn(duration: d)
                case "appear": curve = .linear(duration: 0.001)
                case "wipe", "split", "blinds", "iris", "box", "diamond", "plus", "wheel": curve = .linear(duration: d)
                default: curve = .easeInOut(duration: d)
                }
                withAnimation(curve.delay(effect.delay)) { looks[layer].rest(target) }
            case .emphasis:
                let forward = effect.autoReverse ? Animation.easeInOut(duration: d).repeatCount(Int((runs * 2).rounded()), autoreverses: true) : .easeInOut(duration: d * runs)
                switch effect.style {
                case "spin":
                    let start = looks[layer].rotation
                    withAnimation(.easeInOut(duration: d * runs).delay(effect.delay)) { looks[layer].rotation += effect.turn * runs }
                    if effect.autoReverse { later(effect.delay + d * runs) { withAnimation(.easeInOut(duration: d * runs)) { looks[layer].rotation = start } } }
                case "grow":
                    let (gx, gy) = (looks[layer].growX, looks[layer].growY)
                    withAnimation(forward.delay(effect.delay)) { looks[layer].growX = gx * CGFloat(effect.scaleX); looks[layer].growY = gy * CGFloat(effect.scaleY) }
                    if effect.autoReverse { later(effect.delay + effect.end - effect.delay) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { looks[layer].growX = gx; looks[layer].growY = gy } } }
                case "fade":
                    let was = looks[layer].fade
                    withAnimation(forward.delay(effect.delay)) { looks[layer].fade = effect.opacity }
                    if effect.autoReverse { later(effect.end) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { looks[layer].fade = was } } }
                case "path":
                    let points = effect.motion.map { CGPoint(x: CGFloat($0.x) * page.size.width, y: CGFloat($0.y) * page.size.height) }
                    later(effect.delay) {
                        var t = Transaction(); t.disablesAnimations = true
                        withTransaction(t) { looks[layer].path = points; looks[layer].pathProgress = 0 }
                        DispatchQueue.main.async {
                            withAnimation(.easeInOut(duration: d)) { looks[layer].pathProgress = 1 }
                        }
                        later(d + 0.05) {
                            // Fold the finished path into the resting offset (or go back if it auto-reverses).
                            withTransaction(t) {
                                if !effect.autoReverse, let last = points.last { looks[layer].moved.width += last.x; looks[layer].moved.height += last.y }
                                looks[layer].path = []; looks[layer].pathProgress = 0
                            }
                        }
                    }
                case "teeter":
                    let swings: [Double] = [8, -8, 6, -6, 3, 0]
                    for (i, angle) in swings.enumerated() {
                        later(effect.delay + d * Double(i) / Double(swings.count)) {
                            withAnimation(.easeInOut(duration: d / Double(swings.count))) { looks[layer].teeter = angle }
                        }
                    }
                case "blink":
                    let flashes = max(2, Int(runs * 2))
                    for i in 0..<flashes {
                        later(effect.delay + d * runs * Double(i) / Double(flashes)) { looks[layer].blink = i % 2 == 0 ? 0 : 1 }
                    }
                    later(effect.delay + d * runs) { looks[layer].blink = 1 }
                default:
                    let pulses = max(1, Int(runs.rounded()))
                    for i in 0..<pulses {
                        let at = effect.delay + d * Double(i)
                        later(at) { withAnimation(.easeInOut(duration: d / 2)) { looks[layer].pulse = 1.15 } }
                        later(at + d / 2) { withAnimation(.easeInOut(duration: d / 2)) { looks[layer].pulse = 1 } }
                    }
                }
            }
        }
    }
}

/// How a page comes in (or the previous one goes) during a slide change, at `progress` 0 → 1.
struct DeckTransitionModifier: ViewModifier, Animatable {
    var progress: CGFloat
    let effect: PageTransitionEffect?
    let incoming: Bool
    let size: CGSize
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    private func shift(_ travel: CGFloat) -> CGSize {
        // PowerPoint names the way slides move: "left" brings the new one in from the right.
        switch effect?.direction {
        case "right": return CGSize(width: -travel * size.width, height: 0)
        case "top": return CGSize(width: 0, height: travel * size.height)
        case "bottom": return CGSize(width: 0, height: -travel * size.height)
        default: return CGSize(width: travel * size.width, height: 0)
        }
    }
    func body(content: Content) -> some View {
        let p = max(0, min(1, progress))
        var offset = CGSize.zero, scale: CGFloat = 1, opacity: Double = 1
        var mask = "", edge = ""
        switch effect?.style {
        case "push": offset = shift(incoming ? 1 - p : -p)
        case "cover": if incoming { offset = shift(1 - p) }
        case "uncover": if !incoming { offset = shift(-p) }
        case "fade": if incoming { opacity = Double(p) }
        case "fadeBlack": if incoming { opacity = p < 0.5 ? 0 : 1 }
        case "zoom":
            if incoming { scale = effect?.direction == "out" ? 1.6 - 0.6 * p : 0.3 + 0.7 * p; opacity = Double(p) }
        case "wipe":
            if incoming {
                mask = "wipe"
                edge = ["left": "right", "right": "left", "top": "bottom", "bottom": "top"][effect?.direction ?? ""] ?? "right"
            }
        case "split": if incoming { mask = "split"; edge = "out-" + (effect?.direction ?? "vertical") }
        case "iris": if incoming { mask = effect?.direction == "diamond" ? "diamond" : "iris"; edge = "out" }
        case "wheel": if incoming { mask = "wheel" }
        default: break
        }
        return content
            .mask { DeckRevealMask(kind: mask, edge: edge, reveal: mask.isEmpty ? 1 : p).fill(style: FillStyle(eoFill: true)) }
            .scaleEffect(scale)
            .opacity(opacity)
            .offset(offset)
    }
}

/// The black dip of a "fade through black" slide change.
struct DeckDipModifier: ViewModifier, Animatable {
    var progress: CGFloat
    let active: Bool
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content.overlay(Color.black.opacity(active ? Double(1 - abs(2 * max(0, min(1, progress)) - 1)) : 0).allowsHitTesting(false))
    }
}

/// The page area: the current slide, and during a slide change the previous one sliding (or fading) away.
/// Done by hand rather than with view transitions, so the old page reliably stays until the new one covers it.
struct DeckStage: View {
    @ObservedObject var model: PublicDisplayModel
    @State private var shown: (page: DeckPage, step: Int, token: Int)?
    @State private var outgoing: (page: DeckPage, step: Int, token: Int)?
    @State private var effect: PageTransitionEffect?
    @State private var progress: CGFloat = 1

    var body: some View {
        GeometryReader { g in
            ZStack {
                if let outgoing {
                    DeckPageView(model: model, page: outgoing.page, frozenStep: outgoing.step).id(outgoing.token)
                        .modifier(DeckTransitionModifier(progress: progress, effect: effect, incoming: false, size: g.size))
                        .zIndex(effect?.style == "uncover" ? 1 : 0)
                }
                if let page = model.page {
                    DeckPageView(model: model, page: page).id(model.pageToken)
                        .modifier(DeckTransitionModifier(progress: outgoing == nil ? 1 : progress, effect: outgoing == nil ? nil : effect, incoming: true, size: g.size))
                }
            }
            .modifier(DeckDipModifier(progress: progress, active: outgoing != nil && effect?.style == "fadeBlack"))
        }
        .onAppear { shown = model.page.map { ($0, model.buildStep, model.pageToken) } }
        // A new page resets the step before its token changes: only steps of the page still shown count.
        .onChange(of: model.buildStep) { _, step in if shown?.token == model.pageToken { shown?.step = step } }
        .onChange(of: model.pageToken) { _, token in arrive(token) }
    }

    private func arrive(_ token: Int) {
        let previous = shown
        shown = model.page.map { ($0, model.buildStep, token) }
        guard let transition = model.arrival, let previous else { outgoing = nil; effect = nil; progress = 1; return }
        var still = Transaction(); still.disablesAnimations = true
        withTransaction(still) { outgoing = previous; effect = transition; progress = 0 }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: transition.duration)) { progress = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + transition.duration + 0.1) {
            if shown?.token == token { outgoing = nil }
        }
    }
}
