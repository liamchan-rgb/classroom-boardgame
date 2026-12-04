import Foundation

/// DrawingML custom geometry (`a:custGeom`): guide formulas and paths, turned into outlines in box fractions.
enum PPTXGeometry {
    /// Evaluates DrawingML guide formulas for a shape of `width` × `height` (EMU).
    struct Guides {
        private(set) var values: [String: Double]
        init(width w: Double, height h: Double) {
            let ss = min(w, h), ls = max(w, h)
            values = ["w": w, "h": h, "l": 0, "t": 0, "r": w, "b": h, "hc": w / 2, "vc": h / 2, "ss": ss, "ls": ls,
                      "cd2": 10_800_000, "cd4": 5_400_000, "cd8": 2_700_000, "3cd4": 16_200_000, "3cd8": 8_100_000,
                      "5cd8": 13_500_000, "7cd8": 18_900_000]
            for d in [2, 3, 4, 5, 6, 8, 10, 12, 16, 32] {
                values["wd\(d)"] = w / Double(d); values["hd\(d)"] = h / Double(d); values["ssd\(d)"] = ss / Double(d)
            }
        }
        func value(_ token: String) -> Double {
            if let v = Double(token) { return v }
            return values[token] ?? 0
        }
        mutating func define(_ name: String, formula: String) {
            let p = formula.split(separator: " ").map(String.init)
            guard let op = p.first else { return }
            func a(_ i: Int) -> Double { p.count > i ? value(p[i]) : 0 }
            let toRad = Double.pi / 10_800_000
            let result: Double
            switch op {
            case "val": result = a(1)
            case "*/": result = a(3) == 0 ? 0 : a(1) * a(2) / a(3)
            case "+-": result = a(1) + a(2) - a(3)
            case "+/": result = a(3) == 0 ? 0 : (a(1) + a(2)) / a(3)
            case "?:": result = a(1) > 0 ? a(2) : a(3)
            case "abs": result = abs(a(1))
            case "at2": result = atan2(a(2), a(1)) / toRad
            case "cat2": result = a(1) * cos(atan2(a(3), a(2)))
            case "sat2": result = a(1) * sin(atan2(a(3), a(2)))
            case "cos": result = a(1) * cos(a(2) * toRad)
            case "sin": result = a(1) * sin(a(2) * toRad)
            case "tan": result = a(1) * tan(a(2) * toRad)
            case "max": result = max(a(1), a(2))
            case "min": result = min(a(1), a(2))
            case "mod": result = (a(1) * a(1) + a(2) * a(2) + a(3) * a(3)).squareRoot()
            case "pin": result = a(2) < a(1) ? a(1) : a(2) > a(3) ? a(3) : a(2)
            case "sqrt": result = max(0, a(1)).squareRoot()
            default: result = 0
            }
            values[name] = result.isFinite ? result : 0
        }
    }

    /// The outlines of a `custGeom` for a shape of `width` × `height` EMU, in box fractions.
    static func paths(_ geometry: XMLNode, width: Double, height: Double) -> [SlidePath] {
        var guides = Guides(width: max(1, width), height: max(1, height))
        for list in ["avLst", "gdLst"] {
            for gd in geometry.child(list)?.children ?? [] where gd.name == "gd" {
                if let name = gd.attributes["name"], let fmla = gd.attributes["fmla"] { guides.define(name, formula: fmla) }
            }
        }
        var result: [SlidePath] = []
        for path in geometry.child("pathLst")?.children ?? [] where path.name == "path" {
            // Path coordinates are in the path's own w × h, else in the shape's.
            let pw = Double(path.attributes["w"] ?? "").flatMap { $0 > 0 ? $0 : nil } ?? max(1, width)
            let ph = Double(path.attributes["h"] ?? "").flatMap { $0 > 0 ? $0 : nil } ?? max(1, height)
            var outline = SlidePath()
            outline.fill = path.attributes["fill"] != "none"
            outline.stroke = !["0", "false"].contains(path.attributes["stroke"] ?? "1")
            var current = (x: 0.0, y: 0.0), start = (x: 0.0, y: 0.0)
            func point(_ node: XMLNode?) -> (x: Double, y: Double) {
                (guides.value(node?.attributes["x"] ?? "0"), guides.value(node?.attributes["y"] ?? "0"))
            }
            func frac(_ p: (x: Double, y: Double)) -> SlidePoint { SlidePoint(x: p.x / pw, y: p.y / ph) }
            for command in path.children {
                let pts = command.children.filter { $0.name == "pt" }.map { point($0) }
                switch command.name {
                case "moveTo":
                    guard let p = pts.first else { continue }
                    outline.commands.append(.move(frac(p))); current = p; start = p
                case "lnTo":
                    guard let p = pts.first else { continue }
                    outline.commands.append(.line(frac(p))); current = p
                case "cubicBezTo":
                    guard pts.count >= 3 else { continue }
                    outline.commands.append(.cubic(frac(pts[0]), frac(pts[1]), frac(pts[2]))); current = pts[2]
                case "quadBezTo":
                    guard pts.count >= 2 else { continue }
                    outline.commands.append(.quad(frac(pts[0]), frac(pts[1]))); current = pts[1]
                case "arcTo":
                    let wR = guides.value(command.attributes["wR"] ?? "0"), hR = guides.value(command.attributes["hR"] ?? "0")
                    let st = guides.value(command.attributes["stAng"] ?? "0") / 60000 * .pi / 180
                    let sw = guides.value(command.attributes["swAng"] ?? "0") / 60000 * .pi / 180
                    // Angles are visual angles on the ellipse; turn them into its parameter.
                    func parameter(_ angle: Double) -> Double { atan2(wR * sin(angle), hR * cos(angle)) }
                    let t0 = parameter(st)
                    var t1 = parameter(st + sw)
                    // Keep the sweep's direction and size (atan2 folds it into −π…π).
                    while sw > 0 && t1 < t0 { t1 += 2 * .pi }
                    while sw < 0 && t1 > t0 { t1 -= 2 * .pi }
                    if abs(sw) >= 2 * .pi - 1e-6 { t1 = t0 + (sw > 0 ? 2 : -2) * .pi }
                    let cx = current.x - wR * cos(t0), cy = current.y - hR * sin(t0)
                    let steps = max(2, Int(abs(t1 - t0) / (.pi / 24)))
                    for i in 1...steps {
                        let t = t0 + (t1 - t0) * Double(i) / Double(steps)
                        let p = (x: cx + wR * cos(t), y: cy + hR * sin(t))
                        outline.commands.append(.line(frac(p))); current = p
                    }
                case "close":
                    outline.commands.append(.close); current = start
                default: continue
                }
            }
            if !outline.commands.isEmpty { result.append(outline) }
        }
        return result
    }
}
