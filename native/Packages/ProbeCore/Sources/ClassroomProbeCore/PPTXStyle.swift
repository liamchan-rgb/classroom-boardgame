import Foundation

/// A point in a shape's own box, as a share of its width and height (0…1, may overshoot for callout tails).
public struct SlidePoint: Equatable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// One outline of a custom shape, in box fractions.
public struct SlidePath: Equatable {
    public enum Command: Equatable { case move(SlidePoint), line(SlidePoint), cubic(SlidePoint, SlidePoint, SlidePoint), quad(SlidePoint, SlidePoint), close }
    public var commands: [Command] = []
    public var fill = true
    public var stroke = true
    public init() {}
}

public struct SlideGradientStop: Equatable {
    public var position: Double
    public var color: String
}
/// A linear (angle in degrees, 0 = left→right, clockwise) or radial (from the centre) gradient.
public struct SlideGradient: Equatable {
    public var stops: [SlideGradientStop]
    public var angle: Double = 90
    public var radial = false
}

public struct SlideShadow: Equatable {
    public var color: String
    /// Offset in EMU along `direction` degrees (0 = right, 90 = down) and blur radius in EMU.
    public var distance: Double
    public var direction: Double
    public var blur: Double
}

/// Picture cropping as shares of the source image cut from each side (negative = padding).
public struct SlideCrop: Equatable {
    public var left = 0.0, top = 0.0, right = 0.0, bottom = 0.0
    public init(left: Double = 0, top: Double = 0, right: Double = 0, bottom: Double = 0) { self.left = left; self.top = top; self.right = right; self.bottom = bottom }
    public var isEmpty: Bool { left == 0 && top == 0 && right == 0 && bottom == 0 }
}

/// How a shape is drawn: its outline geometry, fill and line, and (for text) where the text sits inside it.
public struct SlideShapeStyle {
    /// DrawingML preset geometry (`rect`, `roundRect`, `ellipse`, `line`…), or `custom` with `paths`.
    public var kind: String = "rect"
    public var fill: String?
    public var line: String?
    /// Line width in EMU.
    public var lineWidth: Double = 12700
    /// Vertical text anchor: `t`, `ctr` or `b`.
    public var anchor: String = "t"
    /// Text insets in EMU (left, top, right, bottom).
    public var insets: [Double] = [91440, 45720, 91440, 45720]
    /// First preset adjust value (for example the corner radius of a `roundRect`, in 1/100000 of the short side).
    public var adjust: Double?
    public var flipH = false
    public var flipV = false
    /// All preset adjust values by name (`adj`, `adj1`, `adj2`…).
    public var adjusts: [String: Double] = [:]
    /// Custom geometry outlines (kind `custom`).
    public var paths: [SlidePath] = []
    public var gradient: SlideGradient?
    /// A picture filling the shape (or the picture of a `pic`).
    public var imageFill: Data?
    public var crop = SlideCrop()
    /// Picture transparency, 0…1.
    public var imageAlpha: Double = 1
    public var shadow: SlideShadow?
    /// `dash`, `sysDash`, `dot`, `lgDash`… (nil = solid).
    public var dash: String?
    /// Arrow heads at the start / end of a line: `triangle`, `arrow`, `stealth`, `oval`, `diamond`.
    public var headEnd: String?
    public var tailEnd: String?
    /// Clockwise rotation in degrees.
    public var rotation: Double = 0
    /// Text box: wraps at the box width (false = one line per paragraph, `wrap="none"`).
    public var wrap = true
    /// `norm` shrinks text that does not fit, `shape` grows the box, nil leaves it.
    public var autofit: String?
    /// `vert`, `vert270`, `eaVert`, `wordArtVert` (nil = horizontal).
    public var vertical: String?
    /// Line spacing reduction applied by PowerPoint's shrink-on-overflow (0…1).
    public var lineSpacingReduction: Double = 0
    /// The box is a table cell (drawn without its own outline: the table draws the grid).
    public var tableCell = false
    public init() {}
}

/// A chart's cached data, drawn as a simple chart.
public struct SlideChart: Equatable {
    public struct Series: Equatable {
        public var name: String
        public var values: [Double]
        public var color: String?
        /// Pie slice / per-point colours.
        public var pointColors: [Int: String] = [:]
    }
    /// `bar` (horizontal), `column`, `line`, `area`, `pie`, `doughnut`, `scatter`, `radar`.
    public var kind: String
    public var grouping: String = "clustered"
    public var categories: [String]
    public var series: [Series]
    public var title: String?
    public var legend: String?
    public var showValues = false
    public var palette: [String] = []
    public var textColor = "404040"
}

extension XMLNode {
    func child(_ name: String) -> XMLNode? { children.first { $0.name == name } }
}

/// Theme colours and fonts, and the master's colour map (bg1 → lt1 …), used to turn DrawingML colours into hex.
struct SlidePalette {
    var scheme: [String: String] = [:]
    var map: [String: String] = ["bg1": "lt1", "tx1": "dk1", "bg2": "lt2", "tx2": "dk2"]
    var majorFont: String?
    var minorFont: String?
    var majorEastAsian: String?
    var minorEastAsian: String?
    /// The theme's line widths and effect styles (shadows), by index from 1.
    var lineStyles: [XMLNode] = []
    var effectStyles: [XMLNode] = []
    var fillStyles: [XMLNode] = []
    var backgroundStyles: [XMLNode] = []
    /// The colour a `phClr` placeholder colour stands for (from a style reference).
    var placeholder: String?

    mutating func load(theme: XMLNode) {
        if let colours = theme.first("clrScheme") {
            for entry in colours.children {
                for colour in entry.children { if let value = base(colour) { scheme[entry.name] = value; break } }
            }
        }
        func face(_ node: XMLNode?, _ kind: String) -> String? {
            node?.child(kind)?.attributes["typeface"].flatMap { $0.isEmpty ? nil : $0 }
        }
        let major = theme.first("majorFont"), minor = theme.first("minorFont")
        majorFont = face(major, "latin"); minorFont = face(minor, "latin")
        majorEastAsian = face(major, "ea") ?? major?.children.first { $0.name == "font" && $0.attributes["script"] == "Hans" }?.attributes["typeface"]
        minorEastAsian = face(minor, "ea") ?? minor?.children.first { $0.name == "font" && $0.attributes["script"] == "Hans" }?.attributes["typeface"]
        lineStyles = theme.first("lnStyleLst")?.children ?? []
        effectStyles = theme.first("effectStyleLst")?.children ?? []
        fillStyles = theme.first("fillStyleLst")?.children ?? []
        backgroundStyles = theme.first("bgFillStyleLst")?.children ?? []
    }
    /// A theme style list entry (`fillStyleLst`, `bgFillStyleLst`…) as a fill, its `phClr` standing for `ref`'s colour.
    func themeFill(_ list: [XMLNode], index: Int, ref: XMLNode?) -> Fill {
        guard list.indices.contains(index) else { return .unspecified }
        let holder = XMLNode(name: "spPr", attributes: [:]); holder.children = [list[index]]
        return referencing(ref).fill(holder)
    }
    /// Colour-map attributes (`bg1="lt1"` …) from a master's clrMap or a slide's overrideClrMapping.
    mutating func remap(_ node: XMLNode?) {
        guard let node else { return }
        for (key, value) in node.attributes where !key.contains(":") { map[key] = value }
    }
    func font(_ typeface: String?) -> String? {
        guard let typeface, !typeface.isEmpty else { return nil }
        if typeface.hasPrefix("+mj") { return typeface.hasSuffix("-ea") ? (majorEastAsian ?? majorFont) : majorFont }
        if typeface.hasPrefix("+mn") { return typeface.hasSuffix("-ea") ? (minorEastAsian ?? minorFont) : minorFont }
        return typeface
    }

    private static let preset: [String: String] = [
        "black": "000000", "white": "FFFFFF", "red": "FF0000", "green": "008000", "blue": "0000FF", "yellow": "FFFF00",
        "gray": "808080", "grey": "808080", "darkGray": "A9A9A9", "lightGray": "D3D3D3", "orange": "FFA500", "purple": "800080",
        "pink": "FFC0CB", "brown": "A52A2A", "cyan": "00FFFF", "magenta": "FF00FF", "navy": "000080", "gold": "FFD700",
        "silver": "C0C0C0", "lime": "00FF00", "maroon": "800000", "olive": "808000", "teal": "008080", "violet": "EE82EE",
        "skyBlue": "87CEEB", "lightBlue": "ADD8E6", "darkBlue": "00008B", "darkRed": "8B0000", "darkGreen": "006400",
        "lightGreen": "90EE90", "lightYellow": "FFFFE0", "beige": "F5F5DC", "coral": "FF7F50", "tomato": "FF6347",
        "indigo": "4B0082", "turquoise": "40E0D0", "salmon": "FA8072", "khaki": "F0E68C", "tan": "D2B48C", "crimson": "DC143C",
    ]
    /// The colour of one colour element before its modifiers.
    private func base(_ node: XMLNode) -> String? {
        switch node.name {
        case "srgbClr": return node.attributes["val"].map { String($0.prefix(6)).uppercased() }
        case "sysClr": return node.attributes["lastClr"] ?? (node.attributes["val"] == "window" ? "FFFFFF" : "000000")
        case "schemeClr":
            let name = node.attributes["val"] ?? ""
            if name == "phClr" { return placeholder.map { String($0.prefix(6)) } ?? scheme["accent1"] }
            return scheme[map[name] ?? name] ?? scheme[name]
        case "prstClr": return Self.preset[node.attributes["val"] ?? ""]
        case "scrgbClr":
            let parts = ["r", "g", "b"].map { Double(node.attributes[$0] ?? "0") ?? 0 }
            // scRGB is linear light: convert to sRGB.
            return parts.map { v -> String in
                let l = max(0, min(1, v / 100000))
                let s = l <= 0.0031308 ? 12.92 * l : 1.055 * pow(l, 1 / 2.4) - 0.055
                return String(format: "%02X", Int((s * 255).rounded()))
            }.joined()
        case "hslClr":
            let h = (Double(node.attributes["hue"] ?? "0") ?? 0) / 21600000
            let s = (Double(node.attributes["sat"] ?? "0") ?? 0) / 100000, l = (Double(node.attributes["lum"] ?? "0") ?? 0) / 100000
            let (r, g, b) = Self.rgb(h, s, l)
            return [r, g, b].map { String(format: "%02X", Int((max(0, min(1, $0)) * 255).rounded())) }.joined()
        default: return nil
        }
    }
    /// A colour element (srgbClr, schemeClr …) with its modifiers applied, as RRGGBB (or RRGGBBAA when see-through).
    func hex(_ node: XMLNode) -> String? {
        guard let start = base(node), start.count == 6, let value = UInt32(start, radix: 16) else { return nil }
        var r = Double((value >> 16) & 255) / 255, g = Double((value >> 8) & 255) / 255, b = Double(value & 255) / 255
        var alpha = 1.0
        // A placeholder colour carries the reference's alpha.
        if node.attributes["val"] == "phClr", let placeholder, placeholder.count == 8, let a = UInt32(placeholder.suffix(2), radix: 16) { alpha = Double(a) / 255 }
        for modifier in node.children {
            if modifier.name == "comp" { (r, g, b) = (max(r, g, b) + min(r, g, b) - r, max(r, g, b) + min(r, g, b) - g, max(r, g, b) + min(r, g, b) - b); continue }
            if modifier.name == "inv" { (r, g, b) = (1 - r, 1 - g, 1 - b); continue }
            if modifier.name == "gray" { let y = 0.3 * r + 0.59 * g + 0.11 * b; (r, g, b) = (y, y, y); continue }
            guard let amount = Double(modifier.attributes["val"] ?? "").map({ $0 / 100000 }) else { continue }
            switch modifier.name {
            case "lumMod", "lumOff", "satMod", "satOff", "hueMod", "hueOff", "lum", "sat", "hue":
                var (h, s, l) = Self.hsl(r, g, b)
                switch modifier.name {
                case "lumMod": l *= amount
                case "lumOff": l += amount
                case "lum": l = amount
                case "satMod": s *= amount
                case "satOff": s += amount
                case "sat": s = amount
                case "hueMod": h = (h * amount).truncatingRemainder(dividingBy: 1)
                case "hueOff": h = (h + amount * 100000 / 21600000).truncatingRemainder(dividingBy: 1); if h < 0 { h += 1 }
                case "hue": h = amount * 100000 / 21600000
                default: break
                }
                (r, g, b) = Self.rgb(h, max(0, min(1, s)), max(0, min(1, l)))
            case "tint": (r, g, b) = (r * amount + (1 - amount), g * amount + (1 - amount), b * amount + (1 - amount))
            case "shade": (r, g, b) = (r * amount, g * amount, b * amount)
            case "alpha": alpha = amount
            case "alphaMod": alpha *= amount
            case "alphaOff": alpha += amount
            case "redMod": r *= amount
            case "greenMod": g *= amount
            case "blueMod": b *= amount
            default: continue
            }
        }
        var text = [r, g, b].map { String(format: "%02X", Int((max(0, min(1, $0)) * 255).rounded())) }.joined()
        alpha = max(0, min(1, alpha))
        if alpha < 0.999 { text += String(format: "%02X", Int((alpha * 255).rounded())) }
        return text
    }
    /// The first colour element directly inside `container` (for example a solidFill).
    func colour(in container: XMLNode?) -> String? { container?.children.lazy.compactMap { self.hex($0) }.first }
    /// `owner`'s solidFill colour (rPr, defRPr, ln …).
    func solid(_ owner: XMLNode?) -> String? { colour(in: owner?.child("solidFill")) }
    /// A copy whose `phClr` stands for the colour in a style reference (`fillRef`, `lnRef`…).
    func referencing(_ ref: XMLNode?) -> SlidePalette {
        var copy = self
        copy.placeholder = colour(in: ref)
        return copy
    }

    enum Fill { case unspecified, none, colour(String), gradient(SlideGradient), picture(XMLNode) }
    /// The fill a shape properties node (spPr / bgPr / tcPr) asks for.
    func fill(_ properties: XMLNode?) -> Fill {
        guard let properties else { return .unspecified }
        for node in properties.children {
            switch node.name {
            case "noFill": return .none
            case "solidFill": if let c = colour(in: node) { return .colour(c) }
            case "gradFill": if let g = gradient(node) { return .gradient(g) }
            case "pattFill":
                // A pattern reads as a blend of its two colours.
                let fg = colour(in: node.child("fgClr")) ?? "000000", bg = colour(in: node.child("bgClr")) ?? "FFFFFF"
                return .colour(Self.mix(fg, bg, 0.35))
            case "blipFill": return .picture(node)
            case "grpFill": return .unspecified
            default: continue
            }
        }
        return .unspecified
    }
    func gradient(_ node: XMLNode) -> SlideGradient? {
        let stops = (node.child("gsLst")?.children ?? []).compactMap { stop -> SlideGradientStop? in
            guard let c = colour(in: stop) else { return nil }
            return SlideGradientStop(position: (Double(stop.attributes["pos"] ?? "0") ?? 0) / 100000, color: c)
        }.sorted { $0.position < $1.position }
        guard !stops.isEmpty else { return nil }
        var result = SlideGradient(stops: stops)
        if let lin = node.child("lin") { result.angle = (Double(lin.attributes["ang"] ?? "0") ?? 0) / 60000 }
        else if let path = node.child("path"), ["circle", "shape", "rect"].contains(path.attributes["path"] ?? "") { result.radial = true }
        else { result.angle = 90 }
        return result
    }
    /// `a:effectLst` → the outer shadow it holds, if any.
    func shadow(_ effects: XMLNode?) -> SlideShadow? {
        guard let s = effects?.child("outerShdw") ?? effects?.child("prstShdw"), let c = colour(in: s) else { return nil }
        return SlideShadow(color: c, distance: Double(s.attributes["dist"] ?? "0") ?? 0,
                           direction: (Double(s.attributes["dir"] ?? "0") ?? 0) / 60000, blur: Double(s.attributes["blurRad"] ?? "0") ?? 0)
    }

    static func mix(_ a: String, _ b: String, _ share: Double) -> String {
        guard let x = UInt32(a.prefix(6), radix: 16), let y = UInt32(b.prefix(6), radix: 16) else { return a }
        return [16, 8, 0].map { shift -> String in
            let p = Double((x >> shift) & 255), q = Double((y >> shift) & 255)
            return String(format: "%02X", Int((p * share + q * (1 - share)).rounded()))
        }.joined()
    }
    static func hsl(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let high = max(r, g, b), low = min(r, g, b), l = (high + low) / 2
        guard high != low else { return (0, 0, l) }
        let d = high - low, s = l > 0.5 ? d / (2 - high - low) : d / (high + low)
        var h: Double
        if high == r { h = (g - b) / d + (g < b ? 6 : 0) } else if high == g { h = (b - r) / d + 2 } else { h = (r - g) / d + 4 }
        h /= 6
        return (h, s, l)
    }
    static func rgb(_ h: Double, _ s: Double, _ l: Double) -> (Double, Double, Double) {
        guard s > 0 else { return (l, l, l) }
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q
        func channel(_ t0: Double) -> Double {
            var t = t0
            if t < 0 { t += 1 }; if t > 1 { t -= 1 }
            if t < 1 / 6 { return p + (q - p) * 6 * t }
            if t < 1 / 2 { return q }
            if t < 2 / 3 { return p + (q - p) * (2 / 3 - t) * 6 }
            return p
        }
        return (channel(h + 1 / 3), channel(h), channel(h - 1 / 3))
    }
}

/// Spacing in a paragraph: a share of the line (1 = single) or fixed points.
public enum SlideSpacing: Equatable {
    case percent(Double)
    case points(Double)
}

/// A paragraph's bullet: the mark drawn before its first line.
public struct SlideBullet: Equatable {
    public var text: String
    public var font: String?
    public var color: String?
    /// Size relative to the first run (1 = same).
    public var size: Double = 1
}

/// Run formatting gathered from the run itself and every list style it inherits from (first value found wins).
struct SlideTextProps {
    var size: Double?
    var bold: Bool?
    var italic: Bool?
    var colour: String?
    var font: String?
    var eastAsian: String?
    var align: String?
    var underline: Bool?
    var strike: Bool?
    var baseline: Double?
    var spacing: Double?
    var caps: Bool?
    var highlight: String?
    var outline: String??
    var outlineWidth: Double?
    var shadow: SlideShadow??
    var gradientColour: String?
    // Paragraph level
    var lineSpacing: SlideSpacing?
    var spaceBefore: SlideSpacing?
    var spaceAfter: SlideSpacing?
    var marginLeft: Double?
    var indent: Double?
    /// nil = not said yet; .some(nil) = buNone.
    var bulletKind: XMLNode??
    var bulletFont: String?
    var bulletColour: String?
    var bulletSize: Double?

    mutating func take(run properties: XMLNode?, palette: SlidePalette) {
        guard let properties else { return }
        if size == nil, let s = Double(properties.attributes["sz"] ?? "") { size = s / 100 }
        if bold == nil, let b = properties.attributes["b"] { bold = ["1", "true"].contains(b) }
        if italic == nil, let i = properties.attributes["i"] { italic = ["1", "true"].contains(i) }
        if underline == nil, let u = properties.attributes["u"] { underline = u != "none" }
        if strike == nil, let s = properties.attributes["strike"] { strike = s != "noStrike" }
        if baseline == nil, let b = Double(properties.attributes["baseline"] ?? "") { baseline = b / 100000 }
        if spacing == nil, let s = Double(properties.attributes["spc"] ?? "") { spacing = s / 100 }
        if caps == nil, let c = properties.attributes["cap"] { caps = c == "all" }
        if colour == nil {
            if let c = palette.solid(properties) { colour = c }
            else if let g = properties.child("gradFill").flatMap({ palette.gradient($0) }) {
                // Text gradients show their middle colour.
                colour = g.stops[g.stops.count / 2].color
            }
        }
        if highlight == nil, let h = palette.colour(in: properties.child("highlight")) { highlight = h }
        if outline == nil, let ln = properties.child("ln") {
            if ln.child("noFill") != nil { outline = .some(nil) }
            else if let c = palette.solid(ln) { outline = .some(c); outlineWidth = Double(ln.attributes["w"] ?? "") ?? 12700 }
        }
        if shadow == nil, let effects = properties.child("effectLst") { shadow = .some(palette.shadow(effects)) }
        if font == nil { font = palette.font(properties.child("latin")?.attributes["typeface"]) }
        if eastAsian == nil { eastAsian = palette.font(properties.child("ea")?.attributes["typeface"]) }
    }
    /// Paragraph properties (`a:pPr` or a list-style level `a:lvl1pPr` …): alignment, spacing, indents, bullets, default run.
    mutating func take(paragraph level: XMLNode?, palette: SlidePalette) {
        guard let level else { return }
        if align == nil { align = level.attributes["algn"] }
        if marginLeft == nil, let m = Double(level.attributes["marL"] ?? "") { marginLeft = m }
        if indent == nil, let i = Double(level.attributes["indent"] ?? "") { indent = i }
        func spacing(_ node: XMLNode?) -> SlideSpacing? {
            if let p = node?.child("spcPct").flatMap({ Double($0.attributes["val"] ?? "") }) { return .percent(p / 100000) }
            if let p = node?.child("spcPts").flatMap({ Double($0.attributes["val"] ?? "") }) { return .points(p / 100) }
            return nil
        }
        if lineSpacing == nil { lineSpacing = spacing(level.child("lnSpc")) }
        if spaceBefore == nil { spaceBefore = spacing(level.child("spcBef")) }
        if spaceAfter == nil { spaceAfter = spacing(level.child("spcAft")) }
        if bulletKind == nil {
            if level.child("buNone") != nil { bulletKind = .some(nil) }
            else if let b = level.child("buChar") ?? level.child("buAutoNum") { bulletKind = .some(b) }
        }
        if bulletFont == nil, level.child("buFontTx") == nil { bulletFont = level.child("buFont")?.attributes["typeface"] }
        if bulletColour == nil, level.child("buClrTx") == nil { bulletColour = palette.colour(in: level.child("buClr")) }
        if bulletSize == nil {
            if let p = level.child("buSzPct").flatMap({ Double($0.attributes["val"] ?? "") }) { bulletSize = p / 100000 }
        }
        take(run: level.child("defRPr"), palette: palette)
    }
    /// Kept for callers that only want a list level's alignment and default run.
    mutating func take(level: XMLNode?, palette: SlidePalette) { take(paragraph: level, palette: palette) }
}
