import UIKit
import ClassroomProbeCore

/// The outline of a DrawingML shape: what is filled, what is stroked, and the points arrow heads attach to.
struct DeckOutline {
    var path: UIBezierPath
    /// Lines and open curves (connectors, arcs, brackets) are stroked only.
    var filled = true
    /// Darker faces (top of a can, sides of a cube) drawn over the fill.
    var shade: UIBezierPath?
    /// What is stroked when it differs from `path` (inner lines of a cube, a flowchart's bars…).
    var stroke: UIBezierPath?
    /// Start and end of an open outline, with the direction it leaves / arrives (for arrow heads).
    var head: (point: CGPoint, toward: CGPoint)?
    var tail: (point: CGPoint, from: CGPoint)?
}

/// DrawingML preset geometries (the ~150 shapes in PowerPoint's Shapes gallery are covered by family; anything not
/// known is drawn as its box), plus custom geometry paths.
enum DeckShapes {
    static func outline(_ style: SlideShapeStyle, in r: CGRect) -> DeckOutline {
        let w = r.width, h = r.height, ss = min(w, h)
        func a(_ name: String, _ fallback: Double) -> CGFloat {
            CGFloat(style.adjusts[name] ?? (name == "adj" ? style.adjusts["adj1"] : name == "adj1" ? style.adjusts["adj"] : nil) ?? fallback) / 100000
        }
        func p(_ fx: CGFloat, _ fy: CGFloat) -> CGPoint { CGPoint(x: r.minX + fx * w, y: r.minY + fy * h) }
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x, y: r.minY + y) }
        func polygon(_ points: [CGPoint]) -> UIBezierPath {
            let path = UIBezierPath(); path.move(to: points[0]); points.dropFirst().forEach { path.addLine(to: $0) }; path.close(); return path
        }
        func closed(_ path: UIBezierPath) -> DeckOutline { DeckOutline(path: path) }
        func star(_ points: Int, inner: CGFloat) -> UIBezierPath {
            var list: [CGPoint] = []
            for i in 0..<(points * 2) {
                let angle = -CGFloat.pi / 2 + CGFloat(i) * .pi / CGFloat(points)
                let k = i % 2 == 0 ? 1 : inner
                list.append(CGPoint(x: r.midX + cos(angle) * w / 2 * k, y: r.midY + sin(angle) * h / 2 * k))
            }
            return polygon(list)
        }
        func regular(_ sides: Int, rotate: CGFloat = -.pi / 2) -> UIBezierPath {
            polygon((0..<sides).map { i in
                let angle = rotate + CGFloat(i) * 2 * .pi / CGFloat(sides)
                return CGPoint(x: r.midX + cos(angle) * w / 2, y: r.midY + sin(angle) * h / 2)
            })
        }
        func ellipseArc(_ start: CGFloat, _ end: CGFloat, clockwise: Bool = true, rect: CGRect? = nil) -> UIBezierPath {
            // An elliptical arc drawn on a unit circle and stretched into `rect` (angles in degrees, 0 = right, clockwise).
            let box = rect ?? r
            let path = UIBezierPath(arcCenter: .zero, radius: 1, startAngle: start * .pi / 180, endAngle: end * .pi / 180, clockwise: clockwise)
            path.apply(CGAffineTransform(scaleX: box.width / 2, y: box.height / 2).concatenating(CGAffineTransform(translationX: box.midX, y: box.midY)))
            return path
        }
        func open(_ path: UIBezierPath) -> DeckOutline {
            var outline = DeckOutline(path: path, filled: false)
            let points = Self.points(of: path)
            if points.count >= 2 {
                outline.head = (points[0], points[1])
                outline.tail = (points[points.count - 1], points[points.count - 2])
            }
            return outline
        }
        func arrow(right: Bool, notched: Bool = false) -> UIBezierPath {
            let shaft = h * a("adj1", 50000), headLen = min(w, ss * a("adj2", 50000))
            let top = (h - shaft) / 2, bottom = top + shaft
            var list = [pt(0, top), pt(w - headLen, top), pt(w - headLen, 0), pt(w, h / 2), pt(w - headLen, h), pt(w - headLen, bottom), pt(0, bottom)]
            if notched { list.append(pt(min(w - headLen, shaft / 2 * headLen / max(1, h / 2)), h / 2)) }
            let path = polygon(list)
            if !right { path.apply(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2 * r.midX, ty: 0)) }
            return path
        }
        func verticalArrow(down: Bool) -> UIBezierPath {
            let shaft = w * a("adj1", 50000), headLen = min(h, ss * a("adj2", 50000))
            let left = (w - shaft) / 2, right = left + shaft
            let list = down
                ? [pt(left, 0), pt(right, 0), pt(right, h - headLen), pt(w, h - headLen), pt(w / 2, h), pt(0, h - headLen), pt(left, h - headLen)]
                : [pt(w / 2, 0), pt(w, headLen), pt(right, headLen), pt(right, h), pt(left, h), pt(left, headLen), pt(0, headLen)]
            return polygon(list)
        }
        func bracket(_ left: Bool, brace: Bool) -> UIBezierPath {
            let path = UIBezierPath()
            let x0 = left ? r.maxX : r.minX, x1 = left ? r.minX : r.maxX
            if brace {
                let mid = r.minY + h * a("adj2", 50000), xm = left ? r.minX : r.maxX, xh = (x0 + x1) / 2
                path.move(to: CGPoint(x: x0, y: r.minY))
                path.addQuadCurve(to: CGPoint(x: xh, y: r.minY + min(h * 0.1, w)), controlPoint: CGPoint(x: xh, y: r.minY))
                path.addLine(to: CGPoint(x: xh, y: mid - min(h * 0.1, w)))
                path.addQuadCurve(to: CGPoint(x: xm, y: mid), controlPoint: CGPoint(x: xh, y: mid))
                path.addQuadCurve(to: CGPoint(x: xh, y: mid + min(h * 0.1, w)), controlPoint: CGPoint(x: xh, y: mid))
                path.addLine(to: CGPoint(x: xh, y: r.maxY - min(h * 0.1, w)))
                path.addQuadCurve(to: CGPoint(x: x0, y: r.maxY), controlPoint: CGPoint(x: xh, y: r.maxY))
            } else {
                let corner = min(h / 2, ss * a("adj", 8333) * 2)
                path.move(to: CGPoint(x: x0, y: r.minY))
                path.addQuadCurve(to: CGPoint(x: x1, y: r.minY + corner), controlPoint: CGPoint(x: x1, y: r.minY))
                path.addLine(to: CGPoint(x: x1, y: r.maxY - corner))
                path.addQuadCurve(to: CGPoint(x: x0, y: r.maxY), controlPoint: CGPoint(x: x1, y: r.maxY))
            }
            return path
        }
        func callout(body: UIBezierPath) -> DeckOutline {
            // The pointer tip is given relative to the centre in 1/100000 of the width / height.
            let tip = CGPoint(x: r.midX + w * a("adj1", -20833), y: r.midY + h * a("adj2", 62500))
            let angle = atan2(tip.y - r.midY, tip.x - r.midX)
            let spread: CGFloat = 0.18
            let base1 = CGPoint(x: r.midX + cos(angle - spread) * w * 0.32, y: r.midY + sin(angle - spread) * h * 0.32)
            let base2 = CGPoint(x: r.midX + cos(angle + spread) * w * 0.32, y: r.midY + sin(angle + spread) * h * 0.32)
            let pointer = polygon([base1, tip, base2, CGPoint(x: r.midX, y: r.midY)])
            body.append(pointer); body.usesEvenOddFillRule = false
            return DeckOutline(path: body)
        }

        switch style.kind {
        case "custom":
            let path = UIBezierPath()
            var anyFilled = false
            var stroke = UIBezierPath()
            for outline in style.paths {
                let piece = UIBezierPath()
                func q(_ s: SlidePoint) -> CGPoint { CGPoint(x: r.minX + CGFloat(s.x) * w, y: r.minY + CGFloat(s.y) * h) }
                for command in outline.commands {
                    switch command {
                    case .move(let s): piece.move(to: q(s))
                    case .line(let s): if piece.isEmpty { piece.move(to: q(s)) } else { piece.addLine(to: q(s)) }
                    case .cubic(let c1, let c2, let e): if !piece.isEmpty { piece.addCurve(to: q(e), controlPoint1: q(c1), controlPoint2: q(c2)) }
                    case .quad(let c, let e): if !piece.isEmpty { piece.addQuadCurve(to: q(e), controlPoint: q(c)) }
                    case .close: if !piece.isEmpty { piece.close() }
                    }
                }
                if outline.fill { path.append(piece); anyFilled = true }
                if outline.stroke { stroke.append(piece) }
            }
            if !anyFilled {
                var result = open(stroke); result.filled = false; return result
            }
            var result = DeckOutline(path: path)
            if stroke.isEmpty { stroke = UIBezierPath() }
            // A custom shape strokes only the paths marked for it; keep both as one when they match.
            result.shade = nil
            let points = Self.points(of: stroke)
            if points.count >= 2, !Self.isClosed(stroke) {
                result.head = (points[0], points[1]); result.tail = (points[points.count - 1], points[points.count - 2])
            }
            result.path = path
            result.stroke = stroke
            return result
        case "rect", "flowChartProcess", "actionButtonBlank", "textBox": return closed(UIBezierPath(rect: r))
        case "ellipse", "circle", "flowChartConnector": return closed(UIBezierPath(ovalIn: r))
        case "roundRect", "flowChartAlternateProcess":
            return closed(UIBezierPath(roundedRect: r, cornerRadius: min(ss / 2, ss * a("adj", 16667))))
        case "round1Rect":
            let c = min(ss / 2, ss * a("adj", 16667))
            return closed(UIBezierPath(roundedRect: r, byRoundingCorners: [.topRight], cornerRadii: CGSize(width: c, height: c)))
        case "round2SameRect":
            let c = min(ss / 2, ss * a("adj1", 16667))
            return closed(UIBezierPath(roundedRect: r, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: c, height: c)))
        case "round2DiagRect":
            let c = min(ss / 2, ss * a("adj1", 16667))
            return closed(UIBezierPath(roundedRect: r, byRoundingCorners: [.topLeft, .bottomRight], cornerRadii: CGSize(width: c, height: c)))
        case "snip1Rect":
            let c = ss * a("adj", 16667)
            return closed(polygon([pt(0, 0), pt(w - c, 0), pt(w, c), pt(w, h), pt(0, h)]))
        case "snip2SameRect":
            let c = ss * a("adj1", 16667)
            return closed(polygon([pt(c, 0), pt(w - c, 0), pt(w, c), pt(w, h), pt(0, h), pt(0, c)]))
        case "snip2DiagRect":
            let c = ss * a("adj2", 16667)
            return closed(polygon([pt(0, 0), pt(w - c, 0), pt(w, c), pt(w, h), pt(c, h), pt(0, h - c)]))
        case "snipRoundRect":
            let c = ss * a("adj2", 16667)
            return closed(polygon([pt(0, 0), pt(w - c, 0), pt(w, c), pt(w, h), pt(0, h)]))
        case "plaque":
            let c = ss * a("adj", 16667)
            let path = UIBezierPath()
            path.move(to: pt(c, 0)); path.addLine(to: pt(w - c, 0)); path.addArc(withCenter: pt(w, 0), radius: c, startAngle: .pi, endAngle: .pi / 2, clockwise: false)
            path.addLine(to: pt(w, h - c)); path.addArc(withCenter: pt(w, h), radius: c, startAngle: 1.5 * .pi, endAngle: .pi, clockwise: false)
            path.addLine(to: pt(c, h)); path.addArc(withCenter: pt(0, h), radius: c, startAngle: 0, endAngle: 1.5 * .pi, clockwise: false)
            path.addLine(to: pt(0, c)); path.addArc(withCenter: pt(0, 0), radius: c, startAngle: .pi / 2, endAngle: 0, clockwise: false)
            path.close(); return closed(path)
        case "line", "straightConnector1":
            let path = UIBezierPath()
            let startX = style.flipH ? r.maxX : r.minX, endX = style.flipH ? r.minX : r.maxX
            let startY = style.flipV ? r.maxY : r.minY, endY = style.flipV ? r.minY : r.maxY
            path.move(to: CGPoint(x: startX, y: startY)); path.addLine(to: CGPoint(x: endX, y: endY))
            return open(path)
        case "bentConnector2":
            let path = UIBezierPath(); path.move(to: pt(0, 0)); path.addLine(to: pt(w, 0)); path.addLine(to: pt(w, h))
            return open(path)
        case "bentConnector3":
            let x = w * a("adj1", 50000)
            let path = UIBezierPath(); path.move(to: pt(0, 0)); path.addLine(to: pt(x, 0)); path.addLine(to: pt(x, h)); path.addLine(to: pt(w, h))
            return open(path)
        case "bentConnector4", "bentConnector5":
            let x = w * a("adj1", 50000), y = h * a("adj2", 50000)
            let path = UIBezierPath(); path.move(to: pt(0, 0)); path.addLine(to: pt(x, 0)); path.addLine(to: pt(x, y)); path.addLine(to: pt(w, y)); path.addLine(to: pt(w, h))
            return open(path)
        case "curvedConnector2":
            let path = UIBezierPath(); path.move(to: pt(0, 0)); path.addQuadCurve(to: pt(w, h), controlPoint: pt(w, 0))
            return open(path)
        case "curvedConnector3", "curvedConnector4", "curvedConnector5":
            let x = w * a("adj1", 50000)
            let path = UIBezierPath(); path.move(to: pt(0, 0)); path.addCurve(to: pt(w, h), controlPoint1: pt(x, 0), controlPoint2: pt(x, h))
            return open(path)
        case "arc":
            let start = a("adj1", 16200000) * 100000 / 60000, end = a("adj2", 0) * 100000 / 60000
            return open(ellipseArc(start, end))
        case "leftBracket": return open(bracket(true, brace: false))
        case "rightBracket": return open(bracket(false, brace: false))
        case "leftBrace": return open(bracket(true, brace: true))
        case "rightBrace": return open(bracket(false, brace: true))
        case "bracketPair", "bracePair":
            let path = bracket(true, brace: style.kind == "bracePair")
            let left = r.insetBy(dx: 0, dy: 0)
            _ = left
            let leftPart = UIBezierPath(cgPath: path.cgPath)
            leftPart.apply(CGAffineTransform(translationX: -r.maxX, y: 0).concatenating(CGAffineTransform(scaleX: 0.12, y: 1)).concatenating(CGAffineTransform(translationX: r.minX + w * 0.12, y: 0)))
            let rightPart = UIBezierPath(cgPath: bracket(false, brace: style.kind == "bracePair").cgPath)
            rightPart.apply(CGAffineTransform(translationX: -r.minX, y: 0).concatenating(CGAffineTransform(scaleX: 0.12, y: 1)).concatenating(CGAffineTransform(translationX: r.maxX - w * 0.12, y: 0)))
            leftPart.append(rightPart)
            return DeckOutline(path: leftPart, filled: false)
        case "triangle", "flowChartExtract", "isosTriangle":
            let apex = style.kind == "flowChartExtract" ? 0.5 : a("adj", 50000)
            return closed(polygon([p(apex, 0), p(1, 1), p(0, 1)]))
        case "flowChartMerge": return closed(polygon([p(0, 0), p(1, 0), p(0.5, 1)]))
        case "rtTriangle": return closed(polygon([p(0, 0), p(0, 1), p(1, 1)]))
        case "diamond", "flowChartDecision": return closed(polygon([p(0.5, 0), p(1, 0.5), p(0.5, 1), p(0, 0.5)]))
        case "flowChartSort":
            let path = polygon([p(0.5, 0), p(1, 0.5), p(0.5, 1), p(0, 0.5)])
            let line = UIBezierPath(); line.move(to: p(0, 0.5)); line.addLine(to: p(1, 0.5))
            var o = closed(path); o.shade = nil; o.stroke = { let s = UIBezierPath(cgPath: path.cgPath); s.append(line); return s }(); return o
        case "flowChartCollate": return closed(polygon([p(0, 0), p(1, 0), p(0, 1), p(1, 1)]))
        case "parallelogram", "flowChartInputOutput":
            let d = style.kind == "flowChartInputOutput" ? w * 0.2 : ss * a("adj", 25000)
            return closed(polygon([pt(d, 0), pt(w, 0), pt(w - d, h), pt(0, h)]))
        case "trapezoid":
            let d = ss * a("adj", 25000)
            return closed(polygon([pt(d, 0), pt(w - d, 0), pt(w, h), pt(0, h)]))
        case "flowChartManualOperation": return closed(polygon([p(0, 0), p(1, 0), p(0.8, 1), p(0.2, 1)]))
        case "flowChartManualInput": return closed(polygon([p(0, 0.2), p(1, 0), p(1, 1), p(0, 1)]))
        case "pentagon", "flowChartOffpageConnector":
            if style.kind == "flowChartOffpageConnector" { return closed(polygon([p(0, 0), p(1, 0), p(1, 0.8), p(0.5, 1), p(0, 0.8)])) }
            return closed(regular(5))
        case "homePlate":
            let d = min(w, ss * a("adj", 50000))
            return closed(polygon([pt(0, 0), pt(w - d, 0), pt(w, h / 2), pt(w - d, h), pt(0, h)]))
        case "chevron":
            let d = min(w, ss * a("adj", 50000))
            return closed(polygon([pt(0, 0), pt(w - d, 0), pt(w, h / 2), pt(w - d, h), pt(0, h), pt(d, h / 2)]))
        case "hexagon", "flowChartPreparation":
            let d = style.kind == "flowChartPreparation" ? w * 0.2 : min(w / 2, ss * a("adj", 25000))
            return closed(polygon([pt(d, 0), pt(w - d, 0), pt(w, h / 2), pt(w - d, h), pt(d, h), pt(0, h / 2)]))
        case "heptagon": return closed(regular(7))
        case "octagon":
            let d = ss * a("adj", 29289)
            return closed(polygon([pt(d, 0), pt(w - d, 0), pt(w, d), pt(w, h - d), pt(w - d, h), pt(d, h), pt(0, h - d), pt(0, d)]))
        case "decagon": return closed(regular(10, rotate: 0))
        case "dodecagon": return closed(regular(12, rotate: 0))
        case "star4": return closed(star(4, inner: a("adj", 12500) * 2))
        case "star5": return closed(star(5, inner: 0.38))
        case "star6": return closed(star(6, inner: 0.58))
        case "star7": return closed(star(7, inner: 0.6))
        case "star8": return closed(star(8, inner: a("adj", 38250) * 2))
        case "star10": return closed(star(10, inner: 0.72))
        case "star12": return closed(star(12, inner: a("adj", 37500) * 2))
        case "star16": return closed(star(16, inner: a("adj", 37500) * 2))
        case "star24": return closed(star(24, inner: a("adj", 37500) * 2))
        case "star32": return closed(star(32, inner: a("adj", 37500) * 2))
        case "irregularSeal1", "irregularSeal2": return closed(star(11, inner: 0.62))
        case "gear6": return closed(star(6, inner: 0.78))
        case "gear9": return closed(star(9, inner: 0.82))
        case "plus", "mathPlus", "flowChartOr":
            if style.kind == "flowChartOr" {
                let path = UIBezierPath(ovalIn: r)
                var o = closed(path)
                let cross = UIBezierPath(); cross.move(to: p(0.5, 0)); cross.addLine(to: p(0.5, 1)); cross.move(to: p(0, 0.5)); cross.addLine(to: p(1, 0.5))
                o.stroke = { let s = UIBezierPath(ovalIn: r); s.append(cross); return s }(); o.shade = nil; return o
            }
            let d = style.kind == "mathPlus" ? 0.38 : a("adj", 25000)
            let x0 = w * d, x1 = w - x0, y0 = h * d, y1 = h - y0
            let k = style.kind == "mathPlus" ? min(x0, y0) : ss * d
            let (a0, a1, b0, b1) = style.kind == "mathPlus" ? (w / 2 - k / 3, w / 2 + k / 3, h / 2 - k / 3, h / 2 + k / 3) : (k, w - k, k, h - k)
            _ = (x1, y1)
            return closed(polygon([pt(a0, 0), pt(a1, 0), pt(a1, b0), pt(w, b0), pt(w, b1), pt(a1, b1), pt(a1, h), pt(a0, h), pt(a0, b1), pt(0, b1), pt(0, b0), pt(a0, b0)]))
        case "mathMinus": return closed(UIBezierPath(rect: CGRect(x: r.minX + w * 0.12, y: r.midY - h * 0.12, width: w * 0.76, height: h * 0.24)))
        case "mathEqual":
            let path = UIBezierPath(rect: CGRect(x: r.minX + w * 0.12, y: r.minY + h * 0.22, width: w * 0.76, height: h * 0.2))
            path.append(UIBezierPath(rect: CGRect(x: r.minX + w * 0.12, y: r.minY + h * 0.58, width: w * 0.76, height: h * 0.2)))
            return closed(path)
        case "mathNotEqual":
            let path = UIBezierPath(rect: CGRect(x: r.minX + w * 0.12, y: r.minY + h * 0.22, width: w * 0.76, height: h * 0.2))
            path.append(UIBezierPath(rect: CGRect(x: r.minX + w * 0.12, y: r.minY + h * 0.58, width: w * 0.76, height: h * 0.2)))
            path.append(polygon([p(0.6, 0.05), p(0.7, 0.05), p(0.4, 0.95), p(0.3, 0.95)]))
            return closed(path)
        case "mathMultiply":
            let t = 0.12
            return closed(polygon([p(0.12, 0.12 + t), p(0.12 + t, 0.12), p(0.5, 0.5 - t), p(0.88 - t, 0.12), p(0.88, 0.12 + t), p(0.5 + t, 0.5),
                                   p(0.88, 0.88 - t), p(0.88 - t, 0.88), p(0.5, 0.5 + t), p(0.12 + t, 0.88), p(0.12, 0.88 - t), p(0.5 - t, 0.5)]))
        case "mathDivide":
            let path = UIBezierPath(rect: CGRect(x: r.minX + w * 0.12, y: r.midY - h * 0.08, width: w * 0.76, height: h * 0.16))
            path.append(UIBezierPath(ovalIn: CGRect(x: r.midX - ss * 0.1, y: r.minY + h * 0.12, width: ss * 0.2, height: ss * 0.2)))
            path.append(UIBezierPath(ovalIn: CGRect(x: r.midX - ss * 0.1, y: r.maxY - h * 0.12 - ss * 0.2, width: ss * 0.2, height: ss * 0.2)))
            return closed(path)
        case "donut", "noSmoking", "blockArc":
            let t = ss * a("adj", 25000)
            let path = UIBezierPath(ovalIn: r)
            let inner = UIBezierPath(ovalIn: r.insetBy(dx: t, dy: t))
            path.append(inner)
            if style.kind == "noSmoking" {
                let bar = polygon([p(0.2, 0.3), p(0.3, 0.2), p(0.8, 0.7), p(0.7, 0.8)])
                bar.append(path)
                bar.usesEvenOddFillRule = false
                path.append(UIBezierPath()) // keep ring
                let ring = UIBezierPath(ovalIn: r); ring.append(inner.reversing()); ring.append(polygon([p(0.25, 0.32), p(0.32, 0.25), p(0.75, 0.68), p(0.68, 0.75)]))
                return closed(ring)
            }
            if style.kind == "blockArc" {
                let start = a("adj1", 10800000) * 100000 / 60000, end = a("adj2", 0) * 100000 / 60000
                let outer = ellipseArc(start, end)
                let innerRect = r.insetBy(dx: t, dy: t)
                let back = ellipseArc(end, start, clockwise: false, rect: innerRect)
                outer.addLine(to: back.currentPoint == .zero ? outer.currentPoint : Self.points(of: back).first ?? outer.currentPoint)
                outer.append(back); outer.close()
                return closed(outer)
            }
            path.usesEvenOddFillRule = true
            return closed(path)
        case "pie", "chord":
            let start = a("adj1", 0) * 100000 / 60000, end = a("adj2", 16200000) * 100000 / 60000
            let path = ellipseArc(start, end)
            if style.kind == "pie" { path.addLine(to: CGPoint(x: r.midX, y: r.midY)) }
            path.close(); return closed(path)
        case "frame":
            let t = ss * a("adj1", 12500)
            let path = UIBezierPath(rect: r); path.append(UIBezierPath(rect: r.insetBy(dx: t, dy: t))); path.usesEvenOddFillRule = true
            return closed(path)
        case "halfFrame":
            let t1 = ss * a("adj1", 33333), t2 = ss * a("adj2", 33333)
            return closed(polygon([pt(0, 0), pt(w, 0), pt(w - t1 * w / max(1, h), t1), pt(t2, t1), pt(t2, h - t2 * h / max(1, w)), pt(0, h)]))
        case "corner":
            let t1 = ss * a("adj1", 50000), t2 = ss * a("adj2", 50000)
            return closed(polygon([pt(0, 0), pt(t2, 0), pt(t2, h - t1), pt(w, h - t1), pt(w, h), pt(0, h)]))
        case "diagStripe":
            let d = a("adj", 50000)
            return closed(polygon([p(0, d), p(d, 0), p(1, 0), p(0, 1)]))
        case "can", "flowChartMagneticDisk":
            let cap = min(h / 2, ss * a("adj", 25000))
            let top = CGRect(x: r.minX, y: r.minY, width: w, height: cap)
            let path = UIBezierPath()
            path.move(to: pt(0, cap / 2))
            path.addLine(to: pt(0, h - cap / 2))
            path.append(ellipseArc(180, 0, clockwise: false, rect: CGRect(x: r.minX, y: r.maxY - cap, width: w, height: cap)))
            path.addLine(to: pt(w, cap / 2))
            path.append(ellipseArc(0, 180, clockwise: false, rect: top))
            path.close()
            var o = closed(path); o.shade = UIBezierPath(ovalIn: top); return o
        case "cube":
            let d = ss * a("adj", 25000)
            let front = polygon([pt(0, d), pt(w - d, d), pt(w - d, h), pt(0, h)])
            let whole = polygon([pt(d, 0), pt(w, 0), pt(w, h - d), pt(w - d, h), pt(0, h), pt(0, d)])
            var o = closed(whole); let shade = polygon([pt(w - d, d), pt(w, 0), pt(w, h - d), pt(w - d, h)])
            shade.append(polygon([pt(0, d), pt(d, 0), pt(w, 0), pt(w - d, d)])); o.shade = shade
            o.stroke = { let s = UIBezierPath(cgPath: whole.cgPath); s.append(front); return s }()
            return o
        case "bevel":
            let d = ss * a("adj", 12500)
            var o = closed(UIBezierPath(rect: r))
            let inner = CGRect(x: r.minX + d, y: r.minY + d, width: w - 2 * d, height: h - 2 * d)
            let shade = polygon([pt(0, h), pt(d, h - d), pt(w - d, h - d), pt(w, h)]); shade.append(polygon([pt(w, 0), pt(w - d, d), pt(w - d, h - d), pt(w, h)]))
            o.shade = shade
            o.stroke = { let s = UIBezierPath(rect: r); s.append(UIBezierPath(rect: inner)); return s }()
            return o
        case "foldedCorner":
            let d = ss * a("adj", 16667)
            var o = closed(polygon([pt(0, 0), pt(w, 0), pt(w, h - d), pt(w - d, h), pt(0, h)]))
            o.shade = polygon([pt(w, h - d), pt(w - d, h), pt(w - d * 0.8, h - d * 0.8)])
            return o
        case "flowChartTerminator":
            return closed(UIBezierPath(roundedRect: r, cornerRadius: min(h / 2, w / 2)))
        case "flowChartDelay":
            let path = UIBezierPath(); path.move(to: pt(0, 0)); path.addLine(to: pt(w / 2, 0))
            path.addArc(withCenter: pt(w / 2, h / 2), radius: 1, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: true)
            path.removeAllPoints()
            path.move(to: pt(0, 0)); path.addLine(to: pt(w / 2, 0))
            path.append(ellipseArc(-90, 90, rect: CGRect(x: r.minX, y: r.minY, width: w, height: h)))
            path.addLine(to: pt(0, h)); path.close()
            return closed(path)
        case "flowChartDocument", "wave", "doubleWave", "flowChartMultidocument", "flowChartPunchedTape":
            let amp = style.kind == "flowChartDocument" || style.kind == "flowChartMultidocument" ? h * 0.1 : h * a("adj1", 12500)
            let path = UIBezierPath()
            if style.kind == "flowChartDocument" || style.kind == "flowChartMultidocument" {
                path.move(to: pt(0, 0)); path.addLine(to: pt(w, 0)); path.addLine(to: pt(w, h - amp))
                path.addCurve(to: pt(0, h - amp), controlPoint1: pt(w * 0.6, h - amp * 3), controlPoint2: pt(w * 0.4, h + amp))
            } else {
                path.move(to: pt(0, amp))
                path.addCurve(to: pt(w, amp), controlPoint1: pt(w * 0.35, -amp), controlPoint2: pt(w * 0.65, amp * 3))
                path.addLine(to: pt(w, h - amp))
                path.addCurve(to: pt(0, h - amp), controlPoint1: pt(w * 0.65, h - amp * 3), controlPoint2: pt(w * 0.35, h + amp))
            }
            path.close(); return closed(path)
        case "flowChartPredefinedProcess":
            var o = closed(UIBezierPath(rect: r))
            let lines = UIBezierPath(rect: r); lines.move(to: p(0.12, 0)); lines.addLine(to: p(0.12, 1)); lines.move(to: p(0.88, 0)); lines.addLine(to: p(0.88, 1))
            o.stroke = lines; o.shade = nil; return o
        case "flowChartInternalStorage":
            var o = closed(UIBezierPath(rect: r))
            let lines = UIBezierPath(rect: r); lines.move(to: p(0.15, 0)); lines.addLine(to: p(0.15, 1)); lines.move(to: p(0, 0.15)); lines.addLine(to: p(1, 0.15))
            o.stroke = lines; o.shade = nil; return o
        case "flowChartPunchedCard": return closed(polygon([p(0.2, 0), p(1, 0), p(1, 1), p(0, 1), p(0, 0.2)]))
        case "flowChartOnlineStorage", "flowChartMagneticDrum", "flowChartDirectAccessStorage":
            return closed(UIBezierPath(roundedRect: r, cornerRadius: min(h / 2, w / 4)))
        case "flowChartSummingJunction": return closed(UIBezierPath(ovalIn: r))
        case "flowChartDisplay": return closed(polygon([p(0, 0.5), p(0.15, 0), p(0.85, 0), p(1, 0.5), p(0.85, 1), p(0.15, 1)]))
        case "smileyFace":
            let path = UIBezierPath(ovalIn: r)
            var o = closed(path)
            let face = UIBezierPath(ovalIn: r)
            face.append(UIBezierPath(ovalIn: CGRect(x: r.minX + w * 0.3, y: r.minY + h * 0.3, width: w * 0.1, height: h * 0.1)))
            face.append(UIBezierPath(ovalIn: CGRect(x: r.minX + w * 0.6, y: r.minY + h * 0.3, width: w * 0.1, height: h * 0.1)))
            let smile = UIBezierPath(); smile.move(to: p(0.28, 0.65)); smile.addQuadCurve(to: p(0.72, 0.65), controlPoint: p(0.5, 0.85))
            face.append(smile); o.stroke = face; o.shade = nil
            return o
        case "heart":
            let path = UIBezierPath()
            path.move(to: p(0.5, 0.25))
            path.addCurve(to: p(0.5, 1), controlPoint1: p(0.9, -0.15), controlPoint2: p(1.3, 0.5))
            path.addCurve(to: p(0.5, 0.25), controlPoint1: p(-0.3, 0.5), controlPoint2: p(0.1, -0.15))
            path.close(); return closed(path)
        case "lightningBolt":
            return closed(polygon([p(0.39, 0), p(0.6, 0.29), p(0.52, 0.33), p(0.79, 0.57), p(0.71, 0.61), p(1, 1), p(0.48, 0.67), p(0.57, 0.62),
                                   p(0.21, 0.42), p(0.3, 0.37), p(0, 0.2)]))
        case "sun":
            let path = UIBezierPath(ovalIn: r.insetBy(dx: w * 0.25, dy: h * 0.25))
            for i in 0..<8 {
                let angle = CGFloat(i) * .pi / 4
                let tip = CGPoint(x: r.midX + cos(angle) * w / 2, y: r.midY + sin(angle) * h / 2)
                let b1 = CGPoint(x: r.midX + cos(angle - 0.18) * w * 0.32, y: r.midY + sin(angle - 0.18) * h * 0.32)
                let b2 = CGPoint(x: r.midX + cos(angle + 0.18) * w * 0.32, y: r.midY + sin(angle + 0.18) * h * 0.32)
                path.append(polygon([b1, tip, b2]))
            }
            return closed(path)
        case "moon":
            let d = a("adj", 50000)
            let path = ellipseArc(90, 270, clockwise: true, rect: CGRect(x: r.minX, y: r.minY, width: w * 2, height: h))
            path.append(ellipseArc(270, 90, clockwise: false, rect: CGRect(x: r.minX + w * d, y: r.minY, width: w * 2 * (1 - d), height: h)))
            path.close(); return closed(path)
        case "cloud", "cloudCallout":
            let path = UIBezierPath()
            let bumps: [(CGFloat, CGFloat, CGFloat)] = [(0.25, 0.35, 0.22), (0.45, 0.25, 0.25), (0.68, 0.3, 0.22), (0.8, 0.52, 0.2), (0.62, 0.7, 0.24), (0.36, 0.7, 0.24), (0.18, 0.55, 0.2)]
            for (x, y, k) in bumps { path.append(UIBezierPath(ovalIn: CGRect(x: r.minX + (x - k / 2) * w, y: r.minY + (y - k / 2) * h, width: k * w * 1.1, height: k * h * 1.3))) }
            path.append(UIBezierPath(ovalIn: r.insetBy(dx: w * 0.22, dy: h * 0.22)))
            path.usesEvenOddFillRule = false
            if style.kind == "cloudCallout" {
                let tip = CGPoint(x: r.midX + w * a("adj1", -20833), y: r.midY + h * a("adj2", 62500))
                for k: CGFloat in [0.06, 0.04, 0.025] {
                    let t = k == 0.06 ? 0.55 : k == 0.04 ? 0.75 : 0.92
                    let c = CGPoint(x: r.midX + (tip.x - r.midX) * t, y: r.midY + (tip.y - r.midY) * t)
                    path.append(UIBezierPath(ovalIn: CGRect(x: c.x - ss * k, y: c.y - ss * k, width: ss * k * 2, height: ss * k * 2)))
                }
            }
            return closed(path)
        case "teardrop":
            let path = UIBezierPath()
            path.move(to: p(1, 0)); path.addLine(to: p(1, 0.5))
            path.append(ellipseArc(0, 270, rect: r))
            path.close(); return closed(path)
        case "rightArrow", "flowChartArrow": return closed(arrow(right: true))
        case "leftArrow": return closed(arrow(right: false))
        case "notchedRightArrow": return closed(arrow(right: true, notched: true))
        case "stripedRightArrow": return closed(arrow(right: true))
        case "upArrow": return closed(verticalArrow(down: false))
        case "downArrow": return closed(verticalArrow(down: true))
        case "leftRightArrow":
            let shaft = h * a("adj1", 50000), headLen = min(w / 2, ss * a("adj2", 50000))
            let top = (h - shaft) / 2, bottom = top + shaft
            return closed(polygon([pt(0, h / 2), pt(headLen, 0), pt(headLen, top), pt(w - headLen, top), pt(w - headLen, 0), pt(w, h / 2),
                                   pt(w - headLen, h), pt(w - headLen, bottom), pt(headLen, bottom), pt(headLen, h)]))
        case "upDownArrow":
            let shaft = w * a("adj1", 50000), headLen = min(h / 2, ss * a("adj2", 50000))
            let left = (w - shaft) / 2, right = left + shaft
            return closed(polygon([pt(w / 2, 0), pt(w, headLen), pt(right, headLen), pt(right, h - headLen), pt(w, h - headLen), pt(w / 2, h),
                                   pt(0, h - headLen), pt(left, h - headLen), pt(left, headLen), pt(0, headLen)]))
        case "quadArrow", "leftRightUpArrow", "leftUpArrow":
            let s = ss * 0.12, hl = ss * 0.22
            return closed(polygon([pt(w / 2, 0), pt(w / 2 + hl, hl), pt(w / 2 + s, hl), pt(w / 2 + s, h / 2 - s), pt(w - hl, h / 2 - s), pt(w - hl, h / 2 - hl),
                                   pt(w, h / 2), pt(w - hl, h / 2 + hl), pt(w - hl, h / 2 + s), pt(w / 2 + s, h / 2 + s), pt(w / 2 + s, h - hl), pt(w / 2 + hl, h - hl),
                                   pt(w / 2, h), pt(w / 2 - hl, h - hl), pt(w / 2 - s, h - hl), pt(w / 2 - s, h / 2 + s), pt(hl, h / 2 + s), pt(hl, h / 2 + hl),
                                   pt(0, h / 2), pt(hl, h / 2 - hl), pt(hl, h / 2 - s), pt(w / 2 - s, h / 2 - s), pt(w / 2 - s, hl), pt(w / 2 - hl, hl)]))
        case "rightArrowCallout", "leftArrowCallout", "upArrowCallout", "downArrowCallout", "leftRightArrowCallout", "quadArrowCallout":
            let box = style.kind.hasPrefix("right") ? CGRect(x: r.minX, y: r.minY, width: w * 0.66, height: h)
                : style.kind.hasPrefix("left") && !style.kind.hasPrefix("leftRight") ? CGRect(x: r.minX + w * 0.34, y: r.minY, width: w * 0.66, height: h)
                : style.kind.hasPrefix("up") ? CGRect(x: r.minX, y: r.minY + h * 0.34, width: w, height: h * 0.66)
                : style.kind.hasPrefix("down") ? CGRect(x: r.minX, y: r.minY, width: w, height: h * 0.66) : r.insetBy(dx: w * 0.2, dy: h * 0.2)
            let path = UIBezierPath(rect: box)
            var s = style; s.adjusts = [:]
            if style.kind.hasPrefix("right") { s.kind = "rightArrow"; path.append(outline(s, in: CGRect(x: box.maxX - 1, y: r.minY + h * 0.25, width: r.maxX - box.maxX + 1, height: h * 0.5)).path) }
            else if style.kind.hasPrefix("down") { s.kind = "downArrow"; path.append(outline(s, in: CGRect(x: r.minX + w * 0.25, y: box.maxY - 1, width: w * 0.5, height: r.maxY - box.maxY + 1)).path) }
            else if style.kind.hasPrefix("up") { s.kind = "upArrow"; path.append(outline(s, in: CGRect(x: r.minX + w * 0.25, y: r.minY, width: w * 0.5, height: box.minY - r.minY + 1)).path) }
            else if style.kind.hasPrefix("left") { s.kind = "leftArrow"; path.append(outline(s, in: CGRect(x: r.minX, y: r.minY + h * 0.25, width: box.minX - r.minX + 1, height: h * 0.5)).path) }
            path.usesEvenOddFillRule = false
            return closed(path)
        case "uturnArrow", "curvedRightArrow", "curvedLeftArrow", "curvedUpArrow", "curvedDownArrow", "circularArrow", "leftCircularArrow", "leftRightCircularArrow", "bentArrow", "bentUpArrow":
            // Drawn as a thick bent arrow: an arc of the box and a head at its end.
            let t = ss * 0.18
            let path = UIBezierPath()
            path.move(to: pt(0, h)); path.addLine(to: pt(0, h * 0.45))
            path.addQuadCurve(to: pt(w * 0.6, t / 2), controlPoint: pt(0, t / 2))
            path.addLine(to: pt(w * 0.6, 0)); path.addLine(to: pt(w, t * 1.1)); path.addLine(to: pt(w * 0.6, t * 2.2)); path.addLine(to: pt(w * 0.6, t * 1.6))
            path.addQuadCurve(to: pt(t, h * 0.45 + t / 2), controlPoint: pt(t, t * 1.6))
            path.addLine(to: pt(t, h)); path.close()
            return closed(path)
        case "wedgeRectCallout": return callout(body: UIBezierPath(rect: r))
        case "wedgeRoundRectCallout": return callout(body: UIBezierPath(roundedRect: r, cornerRadius: ss * 0.16))
        case "wedgeEllipseCallout": return callout(body: UIBezierPath(ovalIn: r))
        case "borderCallout1", "borderCallout2", "borderCallout3", "callout1", "callout2", "callout3", "accentCallout1", "accentCallout2", "accentCallout3",
             "accentBorderCallout1", "accentBorderCallout2", "accentBorderCallout3":
            var o = closed(UIBezierPath(rect: r))
            let lead = UIBezierPath(rect: r)
            let y1 = a("adj1", 18750), x1 = a("adj2", -8333), y2 = a("adj3", 112500), x2 = a("adj4", -38333)
            lead.move(to: p(x1, y1)); lead.addLine(to: p(x2, y2))
            o.stroke = lead; o.shade = nil; return o
        case "ribbon", "ribbon2", "ellipseRibbon", "ellipseRibbon2", "leftRightRibbon":
            let path = polygon([p(0, 0.2), p(0.2, 0.2), p(0.2, 0), p(0.8, 0), p(0.8, 0.2), p(1, 0.2), p(0.9, 0.5), p(1, 0.8), p(0.8, 0.8), p(0.8, 1), p(0.2, 1), p(0.2, 0.8), p(0, 0.8), p(0.1, 0.5)])
            var o = closed(path); o.shade = polygon([p(0.2, 0.8), p(0.2, 1), p(0.12, 0.8)]); return o
        case "verticalScroll", "horizontalScroll":
            var o = closed(UIBezierPath(roundedRect: r, cornerRadius: ss * 0.1))
            o.shade = style.kind == "horizontalScroll" ? UIBezierPath(ovalIn: CGRect(x: r.minX, y: r.minY, width: ss * 0.2, height: ss * 0.2))
                : UIBezierPath(ovalIn: CGRect(x: r.minX, y: r.minY, width: ss * 0.2, height: ss * 0.2))
            return o
        case "chartPlus", "chartX", "chartStar": return closed(UIBezierPath(rect: r))
        default:
            if style.kind.hasPrefix("actionButton") { return closed(UIBezierPath(rect: r)) }
            if style.kind.hasPrefix("flowChart") { return closed(UIBezierPath(rect: r)) }
            return closed(UIBezierPath(rect: r))
        }
    }

    /// The outline and its stroke path (which may differ from the filled one).
    static func shape(_ style: SlideShapeStyle, in r: CGRect) -> (outline: DeckOutline, stroke: UIBezierPath) {
        let o = outline(style, in: r)
        return (o, o.stroke ?? o.path)
    }

    static func points(of path: UIBezierPath) -> [CGPoint] {
        var result: [CGPoint] = []
        path.cgPath.applyWithBlock { element in
            let e = element.pointee
            switch e.type {
            case .moveToPoint, .addLineToPoint: result.append(e.points[0])
            case .addQuadCurveToPoint: result.append(e.points[0]); result.append(e.points[1])
            case .addCurveToPoint: result.append(e.points[1]); result.append(e.points[2])
            default: break
            }
        }
        // Drop repeated points so arrow directions are defined.
        var cleaned: [CGPoint] = []
        for point in result where cleaned.last.map({ hypot($0.x - point.x, $0.y - point.y) > 0.01 }) ?? true { cleaned.append(point) }
        return cleaned
    }
    static func isClosed(_ path: UIBezierPath) -> Bool {
        var closed = false
        path.cgPath.applyWithBlock { if $0.pointee.type == .closeSubpath { closed = true } }
        return closed
    }
}
