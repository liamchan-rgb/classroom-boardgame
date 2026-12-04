import Foundation

/// What a PowerPoint animation effect acts on: a whole shape (or group, table, chart, diagram), or some of its
/// paragraphs (bullets built one by one).
public struct SlideAnimationTarget: Hashable {
    public var shapeID: Int
    /// Paragraph indices in the shape's text body, nil for the whole shape.
    public var paragraphs: ClosedRange<Int>?
    public init(shapeID: Int, paragraphs: ClosedRange<Int>? = nil) { self.shapeID = shapeID; self.paragraphs = paragraphs }
}

public enum SlideEffectKind: String { case entrance, exit, emphasis }

/// One effect, reduced to what the classroom display can show.
///
/// Entrance / exit `style`: appear, fade, fly, float, wipe, split, blinds, iris, box, diamond, plus, wheel, zoom,
/// bounce, swivel, flip, growTurn, pinwheel, spinner, revolve. Emphasis: pulse, spin, grow, teeter, blink, fade
/// (transparency), path (motion path).
public struct SlideEffect: Equatable {
    public var target: SlideAnimationTarget
    public var kind: SlideEffectKind
    public var style: String
    /// "left" / "right" / "top" / "bottom" (fly, wipe, float); for split / iris "in" or "out" plus "horizontal" /
    /// "vertical"; "" when the effect has no direction.
    public var direction: String
    /// Seconds after the click (with-previous / after-previous chains add up here).
    public var delay: Double
    /// One run of the effect (repeats come on top).
    public var duration: Double
    /// Motion path points (shares of the slide width / height, relative to where the object stands; starts at 0,0).
    public var motion: [SlidePoint] = []
    /// Grow/shrink end size (1 = unchanged).
    public var scaleX: Double = 1
    public var scaleY: Double = 1
    /// Spin amount in degrees (clockwise).
    public var turn: Double = 0
    /// Transparency emphasis: the opacity it ends at.
    public var opacity: Double = 1
    /// How many times it plays (fractions allowed); `.infinity` for "until next click" (shown as a few runs).
    public var repeats: Double = 1
    /// Plays backwards after each run, ending where it started.
    public var autoReverse = false

    public init(target: SlideAnimationTarget, kind: SlideEffectKind, style: String, direction: String, delay: Double, duration: Double) {
        self.target = target; self.kind = kind; self.style = style; self.direction = direction; self.delay = delay; self.duration = duration
    }
    /// Seconds from the click until the effect is over.
    public var end: Double { delay + duration * (repeats.isFinite ? max(1, repeats) : 3) * (autoReverse ? 2 : 1) }
}

/// The slide's build: effects that run by themselves when the slide appears, then one group per click.
public struct SlideBuild: Equatable {
    public var entry: [SlideEffect] = []
    public var clicks: [[SlideEffect]] = []
    public var isEmpty: Bool { entry.isEmpty && clicks.isEmpty }
    public var all: [SlideEffect] { entry + clicks.flatMap { $0 } }
    public init(entry: [SlideEffect] = [], clicks: [[SlideEffect]] = []) { self.entry = entry; self.clicks = clicks }
}

/// Slide change effect: push, cover, uncover, wipe, split, iris, wheel, zoom, fade or fadeBlack.
public struct PageTransitionEffect: Equatable {
    public var style: String
    public var direction: String
    public var duration: Double
    public init(style: String, direction: String, duration: Double) { self.style = style; self.direction = direction; self.duration = duration }
}

enum PPTXAnimations {
    /// Reads `p:timing`: the main sequence, then shape-triggered sequences appended as further clicks (the
    /// classroom display steps through everything with the same "next" control). Media commands are skipped.
    static func build(_ slide: XMLNode, warnings: inout [String]) -> SlideBuild {
        guard let timing = slide.first("timing") else { return SlideBuild() }
        let sequences = timing.descendants("cTn").filter { ["mainSeq", "interactiveSeq"].contains($0.attributes["nodeType"] ?? "") }
        guard !sequences.isEmpty else { return SlideBuild() }
        var result = SlideBuild()
        var unsupported = Set<String>()
        for sequence in sequences {
            let interactive = sequence.attributes["nodeType"] == "interactiveSeq"
            for (index, group) in childTimeNodes(sequence).enumerated() {
                var effects = collect(group, offset: 0, unsupported: &unsupported)
                // Shape-triggered effects wait for a click here; the first group of the main sequence that does not
                // wait for a click plays on entry; later ones chain after the previous group.
                let waits = (interactive && index == 0) || delayText(group) == "indefinite"
                if waits { result.clicks.append(effects); continue }
                if result.clicks.isEmpty { result.entry += effects; continue }
                let start = result.clicks[result.clicks.count - 1].map(\.end).max() ?? 0
                for i in effects.indices { effects[i].delay += start }
                result.clicks[result.clicks.count - 1] += effects
            }
        }
        result.clicks.removeAll { $0.isEmpty }
        if unsupported.contains("other") { warnings.append("部分动画类型（媒体播放等）已跳过。") }
        return result
    }

    static func transition(_ slide: XMLNode) -> PageTransitionEffect? {
        guard let node = slide.first("transition") else { return nil }
        let speed: Double = ["fast": 0.5, "med": 0.75, "slow": 1.0][node.attributes["spd"] ?? "fast"] ?? 0.5
        let duration = min(3, max(0.2, Double(node.attribute("dur") ?? "").map { $0 / 1000 } ?? speed))
        guard let effect = node.children.first(where: { !["sndAc", "extLst"].contains($0.name) }) else {
            // A transition with only timing (advance after) has no visual change.
            return nil
        }
        let side: [String: String] = ["l": "left", "r": "right", "u": "top", "d": "bottom",
                                      "lu": "left", "ld": "left", "ru": "right", "rd": "right"]
        let dir = effect.attributes["dir"] ?? ""
        func make(_ style: String, _ direction: String = "") -> PageTransitionEffect {
            PageTransitionEffect(style: style, direction: direction, duration: duration)
        }
        switch effect.name {
        case "push", "pan": return make("push", side[dir] ?? "left")
        case "cover", "ferris", "conveyor", "gallery", "switch", "flip", "cube", "box", "rotate", "orbit", "prism":
            return make("cover", side[dir] ?? (dir == "r" ? "right" : "left"))
        case "pull", "reveal", "curtains", "airplane", "fracture", "crush", "peelOff", "pageCurlSingle", "pageCurlDouble":
            return make("uncover", side[dir] ?? "left")
        case "wipe", "strips", "randomBar", "blinds", "checker", "comb", "shred":
            return make("wipe", side[dir] ?? (dir == "lu" || dir == "ru" ? "top" : "left"))
        case "split", "doors", "window", "barn":
            return make("split", effect.attributes["orient"] == "horz" || dir == "horz" ? "horizontal" : "vertical")
        case "circle", "diamond", "plus", "ripple", "honeycomb", "vortex", "glitter", "shape":
            return make("iris", effect.name == "diamond" ? "diamond" : "circle")
        case "wheel", "wheelReverse", "wedge", "clock", "radial":
            return make("wheel")
        case "zoom", "flythrough", "warp", "newsflash":
            return make("zoom", dir == "out" ? "out" : "in")
        case "cut": return effect.attributes["thruBlk"] == "1" ? make("fadeBlack") : nil
        case "fade": return effect.attributes["thruBlk"] == "1" ? make("fadeBlack") : make("fade")
        case "flash": return make("fadeBlack")
        default: return make("fade")
        }
    }

    /// The `cTn` of each `par`/`seq` directly inside a time node's child list.
    private static func childTimeNodes(_ cTn: XMLNode) -> [XMLNode] {
        (cTn.children.first { $0.name == "childTnLst" }?.children ?? [])
            .filter { $0.name == "par" || $0.name == "seq" }
            .compactMap { $0.children.first { $0.name == "cTn" } }
    }
    private static func delayText(_ cTn: XMLNode) -> String? {
        cTn.children.first { $0.name == "stCondLst" }?.children.first { $0.name == "cond" }?.attributes["delay"]
    }
    private static func collect(_ cTn: XMLNode, offset: Double, unsupported: inout Set<String>) -> [SlideEffect] {
        let start = offset + (Double(delayText(cTn) ?? "") ?? 0) / 1000
        guard let presetClass = cTn.attributes["presetClass"] else {
            return childTimeNodes(cTn).flatMap { collect($0, offset: start, unsupported: &unsupported) }
        }
        let kind: SlideEffectKind
        switch presetClass {
        case "entr": kind = .entrance
        case "exit": kind = .exit
        case "emph", "path": kind = .emphasis
        default: unsupported.insert("other"); return []
        }
        guard let target = cTn.first("spTgt"), let shape = Int(target.attributes["spid"] ?? "") else { unsupported.insert("other"); return [] }
        var paragraphs: ClosedRange<Int>?
        if let range = target.first("pRg"), let low = Int(range.attributes["st"] ?? ""), let high = Int(range.attributes["end"] ?? ""), low >= 0, high >= low {
            paragraphs = low...high
        }
        let behaviours = cTn.descendants("cBhvr").compactMap { $0.child("cTn") }
        let durations = (behaviours.isEmpty ? Array(cTn.descendants("cTn").dropFirst()) : behaviours).compactMap { Double($0.attributes["dur"] ?? "") }
        let duration = min(20, max(0, (durations.max() ?? 500) / 1000))
        let preset = Int(cTn.attributes["presetID"] ?? "") ?? 10, subtype = Int(cTn.attributes["presetSubtype"] ?? "") ?? 0
        let filter = cTn.first("animEffect")?.attributes["filter"] ?? ""
        var effect = SlideEffect(target: SlideAnimationTarget(shapeID: shape, paragraphs: paragraphs), kind: kind,
                                 style: "fade", direction: "", delay: start, duration: duration)
        // Repeats and auto-reverse sit on the effect's own node or its behaviours.
        let repeatText = cTn.attributes["repeatCount"] ?? behaviours.lazy.compactMap { $0.attributes["repeatCount"] }.first
        if let repeatText { effect.repeats = repeatText == "indefinite" ? .infinity : max(0.1, (Double(repeatText) ?? 1000) / 1000) }
        effect.autoReverse = (cTn.attributes["autoRev"] ?? behaviours.lazy.compactMap { $0.attributes["autoRev"] }.first) == "1"
        func side(_ value: Int, fallback: String) -> String {
            switch value { case 1, 3, 9: return "top"; case 2: return "right"; case 4, 6, 12: return "bottom"; case 8: return "left"; default: return fallback }
        }
        if presetClass == "path" || cTn.first("animMotion") != nil && kind == .emphasis {
            effect.style = "path"
            effect.motion = motionPath(cTn.first("animMotion")?.attributes["path"] ?? "")
            if effect.motion.count < 2 { effect.style = "pulse" }
            return [effect]
        }
        if kind == .emphasis {
            if let rot = cTn.first("animRot") {
                effect.style = "spin"; effect.turn = (Double(rot.attributes["by"] ?? "21600000") ?? 21600000) / 60000
            } else if let scale = cTn.first("animScale"), let by = scale.child("by") {
                effect.style = "grow"
                effect.scaleX = (Double(by.attributes["x"] ?? "100000") ?? 100000) / 100000
                effect.scaleY = (Double(by.attributes["y"] ?? "100000") ?? 100000) / 100000
                if preset == 26 || preset == 27 { effect.style = "pulse" }
            } else if preset == 9, let to = cTn.descendants("anim").first(where: { $0.first("attrName")?.text == "style.opacity" })?.first("strVal")?.attributes["val"] ?? cTn.descendants("anim").first?.attributes["to"] {
                effect.style = "fade"; effect.opacity = max(0, min(1, Double(to) ?? 0.5))
            } else {
                switch preset {
                case 8: effect.style = "spin"; effect.turn = 360
                case 30, 32: effect.style = "teeter"
                case 33, 35, 36: effect.style = "blink"
                case 6: effect.style = "grow"; effect.scaleX = 1.5; effect.scaleY = 1.5
                case 9: effect.style = "fade"; effect.opacity = 0.5
                default: effect.style = "pulse"
                }
            }
            return [effect]
        }
        switch preset {
        case 1, 11, 27: effect.style = "appear"
        case 2, 7, 28, 34, 38, 41, 48, 51, 52, 54: effect.style = "fly"
            effect.direction = side(subtype, fallback: preset == 28 || preset == 52 ? "bottom" : preset == 48 ? "top" : "bottom")
        case 12: effect.style = "wipe"; effect.direction = side(subtype, fallback: "bottom")
        case 3, 14, 5: effect.style = "blinds"; effect.direction = subtype == 5 || filter.contains("vertical") ? "vertical" : "horizontal"
        case 18, 22: effect.style = "wipe"; effect.direction = side(subtype, fallback: "left")
        case 16, 39: effect.style = "split"; effect.direction = splitDirection(filter: filter, subtype: subtype)
        case 6: effect.style = "iris"; effect.direction = filter.contains("out") || subtype == 32 ? "out" : "in"
        case 4: effect.style = "box"; effect.direction = filter.contains("out") || subtype == 32 ? "out" : "in"
        case 8: effect.style = "diamond"; effect.direction = filter.contains("out") || subtype == 32 ? "out" : "in"
        case 13: effect.style = "plus"; effect.direction = filter.contains("out") || subtype == 32 ? "out" : "in"
        case 20, 21: effect.style = "wheel"
        case 15, 17, 23, 29, 50, 53, 55: effect.style = "zoom"
        case 25, 26: effect.style = "bounce"; effect.direction = "top"
        case 30, 37, 42: effect.style = "float"; effect.direction = side(subtype, fallback: "bottom")
        case 47: effect.style = "float"; effect.direction = "top"
        case 19, 45: effect.style = "swivel"
        case 40, 56, 58: effect.style = "flip"
        case 31: effect.style = "growTurn"
        case 35: effect.style = "pinwheel"
        case 49: effect.style = "spinner"
        case 43: effect.style = "revolve"
        default:
            // Unknown or custom presets: go by the visual filter they use.
            if filter.hasPrefix("wipe") { effect.style = "wipe"; effect.direction = filterSide(filter) }
            else if filter.hasPrefix("barn") { effect.style = "split"; effect.direction = splitDirection(filter: filter, subtype: 0) }
            else if filter.hasPrefix("circle") { effect.style = "iris"; effect.direction = filter.contains("out") ? "out" : "in" }
            else if filter.hasPrefix("box") { effect.style = "box"; effect.direction = filter.contains("out") ? "out" : "in" }
            else if filter.hasPrefix("diamond") { effect.style = "diamond"; effect.direction = filter.contains("out") ? "out" : "in" }
            else if filter.hasPrefix("wheel") || filter.hasPrefix("wedge") { effect.style = "wheel" }
            else if filter.hasPrefix("blinds") || filter.hasPrefix("randombar") || filter.hasPrefix("checkerboard") || filter.hasPrefix("strips") {
                effect.style = "blinds"; effect.direction = filter.contains("vertical") ? "vertical" : "horizontal"
            } else if filter.hasPrefix("slide") { effect.style = "fly"; effect.direction = filterSide(filter) }
            else if cTn.first("animScale") != nil { effect.style = "zoom" }
            else if cTn.descendants("anim").contains(where: { ["ppt_x", "ppt_y"].contains($0.attributes["attrName"] ?? $0.first("attrName")?.text ?? "") }) {
                effect.style = "fly"; effect.direction = side(subtype, fallback: "bottom")
            } else { effect.style = "fade" }
        }
        if effect.style == "appear" { effect.duration = 0 }
        return [effect]
    }

    private static func filterSide(_ filter: String) -> String {
        if filter.contains("(up)") || filter.contains("fromBottom") { return "bottom" }
        if filter.contains("(down)") || filter.contains("fromTop") { return "top" }
        if filter.contains("(right)") || filter.contains("fromLeft") { return "left" }
        if filter.contains("(left)") || filter.contains("fromRight") { return "right" }
        return "left"
    }
    /// "in"/"out" + "horizontal"/"vertical": barn doors opening from (out) or closing to (in) the middle line.
    private static func splitDirection(filter: String, subtype: Int) -> String {
        let way = filter.contains("in") ? "in" : filter.contains("out") ? "out" : [21, 42].contains(subtype) ? "in" : "out"
        let orient = filter.lowercased().contains("horizontal") || [21, 26].contains(subtype) ? "horizontal" : "vertical"
        return way + "-" + orient
    }

    /// A DrawingML motion path ("M 0 0 L 0.25 0.1 C … E"): its points, relative to the start, as shares of the slide.
    static func motionPath(_ text: String) -> [SlidePoint] {
        var tokens = text.replacingOccurrences(of: ",", with: " ").split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).map(String.init)
        var points: [SlidePoint] = []
        var command = "M", current = SlidePoint(x: 0, y: 0), start = current
        func number() -> Double? {
            guard let first = tokens.first, let value = Double(first) else { return nil }
            tokens.removeFirst(); return value
        }
        func pair() -> SlidePoint? {
            guard let x = number(), let y = number() else { return nil }
            return SlidePoint(x: x, y: y)
        }
        var guardCount = 0
        while !tokens.isEmpty, guardCount < 10_000 {
            guardCount += 1
            if let letter = tokens.first, Double(letter) == nil {
                tokens.removeFirst()
                command = letter
                if letter.uppercased() == "Z" { points.append(start); current = start; continue }
                if letter.uppercased() == "E" { break }
            }
            let relative = command == command.lowercased()
            func absolute(_ p: SlidePoint) -> SlidePoint { relative ? SlidePoint(x: current.x + p.x, y: current.y + p.y) : p }
            switch command.uppercased() {
            case "M", "L":
                guard let p = pair() else { tokens.removeAll(); break }
                current = absolute(p)
                if command.uppercased() == "M" { start = current }
                points.append(current)
            case "C":
                guard let a = pair(), let b = pair(), let c = pair() else { tokens.removeAll(); break }
                let p0 = current, p1 = absolute(a), p2 = absolute(b), p3 = absolute(c)
                for i in 1...12 {
                    let t = Double(i) / 12, u = 1 - t
                    let x = u * u * u * p0.x + 3 * u * u * t * p1.x + 3 * u * t * t * p2.x + t * t * t * p3.x
                    let y = u * u * u * p0.y + 3 * u * u * t * p1.y + 3 * u * t * t * p2.y + t * t * t * p3.y
                    points.append(SlidePoint(x: x, y: y))
                }
                current = p3
            default:
                _ = number()
            }
        }
        guard let first = points.first else { return [] }
        // Paths are relative to the object's position: start them at 0,0.
        return points.map { SlidePoint(x: $0.x - first.x, y: $0.y - first.y) }
    }
}
