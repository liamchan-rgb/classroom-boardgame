import UIKit
import ImageIO
import ClassroomProbeCore

/// Renders one slide to a 1280-wide picture. Thread-safe (UIGraphicsImageRenderer / text drawing), so imports can
/// render the first page in the background.
enum DeckRenderer {
    struct Result {
        var page: DeckPage
        var warnings: [String]
    }

    static func render(_ slide: ParsedSlide) throws -> Result {
        let width: CGFloat = 1280
        let scale = width / CGFloat(slide.width)
        let size = CGSize(width: width, height: CGFloat(slide.height) * scale)
        var warnings = slide.warnings
        // Decode each picture once, downsampled to what the page needs: huge photos no longer fail the import, and
        // formats iOS cannot draw (EMF/WMF from Office) are skipped with a note instead of rejecting the whole deck.
        var pictures: [Int: UIImage] = [:]
        func rectangle(_ frame: SlideRect) -> CGRect {
            CGRect(x: CGFloat(frame.x) * scale, y: CGFloat(frame.y) * scale,
                   width: CGFloat(frame.width) * scale, height: CGFloat(frame.height) * scale)
        }
        func frameOf(_ element: SlideElement) -> CGRect {
            switch element { case .image(let f, _), .shape(let f, _, _), .text(let f, _, _): return rectangle(f) }
        }
        for (index, element) in slide.elements.enumerated() {
            let data: Data
            if case .image(_, let bytes) = element { data = bytes }
            else if let bytes = slide.styles[index]?.imageFill { data = bytes }
            else { continue }
            let frame = frameOf(element)
            let crop = slide.styles[index]?.crop ?? SlideCrop()
            let across: Double = 1 - crop.left - crop.right, down: Double = 1 - crop.top - crop.bottom
            let share = CGFloat(max(0.05, min(across, down)))
            let longest = max(frame.width, frame.height) / share
            if let picture = downsampled(data, maxPixels: max(64, min(3000, longest * 2))) { pictures[index] = picture }
            else { warnings.append("有图片格式不支持（例如 EMF/WMF 矢量图），已跳过。") }
        }
        // Fonts the deck names that this device shows with a stand-in.
        var substitutes: [String: String] = [:]
        for element in slide.elements {
            guard case .text(_, let list, _) = element else { continue }
            for run in list.flatMap(\.runs) {
                for name in [run.fontName, run.eastAsianFont].compactMap({ $0 }) where substitutes[name] == nil {
                    let family = DeckFonts.family(name) ?? "系统字体"
                    substitutes[name] = family.caseInsensitiveCompare(name) == .orderedSame ? "" : family
                }
            }
        }
        for (name, family) in substitutes where !family.isEmpty { warnings.append("字体“\(name)”以“\(family)”显示。") }

        /// The shape's own rotation and flips, about the centre of its box.
        func place(_ style: SlideShapeStyle?, _ rect: CGRect, in context: CGContext, mirror: Bool) {
            guard let style else { return }
            let isLine = style.kind == "line" || style.kind == "straightConnector1"
            let flipH = mirror && style.flipH && !isLine, flipV = mirror && style.flipV && !isLine
            guard style.rotation != 0 || flipH || flipV else { return }
            context.translateBy(x: rect.midX, y: rect.midY)
            if style.rotation != 0 { context.rotate(by: CGFloat(style.rotation) * .pi / 180) }
            if flipH || flipV { context.scaleBy(x: flipH ? -1 : 1, y: flipV ? -1 : 1) }
            context.translateBy(x: -rect.midX, y: -rect.midY)
        }
        /// Fill, picture, shading, line and arrow heads of a shape (already placed).
        func paint(_ style: SlideShapeStyle, _ rect: CGRect, picture: UIImage?, in context: CGContext) {
            let (outline, strokePath) = DeckShapes.shape(style, in: rect)
            let hasFill = outline.filled && (style.fill != nil || style.gradient != nil || picture != nil)
            let lineColour = style.line.map(color)
            guard hasFill || lineColour != nil else { return }
            context.saveGState()
            if let shadow = style.shadow { setShadow(shadow, scale: scale, in: context); context.beginTransparencyLayer(auxiliaryInfo: nil) }
            if hasFill {
                if let picture {
                    context.saveGState(); outline.path.addClip()
                    drawPicture(picture, in: rect, crop: style.crop, alpha: style.imageAlpha)
                    context.restoreGState()
                } else if let gradient = style.gradient {
                    context.saveGState(); outline.path.addClip()
                    drawGradient(gradient, in: outline.path.bounds.union(rect), context: context)
                    context.restoreGState()
                } else if let fill = style.fill {
                    color(fill).setFill(); outline.path.fill()
                }
                if let shade = outline.shade { UIColor(white: 0, alpha: 0.16).setFill(); shade.fill() }
            }
            if let lineColour {
                let lineWidth = max(0.5, CGFloat(style.lineWidth) * scale)
                lineColour.setStroke()
                strokePath.lineWidth = lineWidth
                strokePath.lineJoinStyle = .round
                if let dash = style.dash {
                    let pattern: [CGFloat]
                    switch dash {
                    case "sysDot", "dot": pattern = [1, 1]
                    case "sysDash": pattern = [3, 1]
                    case "lgDash": pattern = [8, 3]
                    case "dashDot", "sysDashDot": pattern = [4, 3, 1, 3]
                    case "lgDashDot": pattern = [8, 3, 1, 3]
                    case "lgDashDotDot", "sysDashDotDot": pattern = [8, 3, 1, 3, 1, 3]
                    default: pattern = [4, 3]
                    }
                    strokePath.setLineDash(pattern.map { $0 * lineWidth }, count: pattern.count, phase: 0)
                    if dash.contains("ot") { strokePath.lineCapStyle = .round }
                }
                strokePath.stroke()
                lineColour.setFill()
                if let head = outline.head, let kind = style.headEnd { arrowHead(kind, at: head.point, from: head.toward, width: lineWidth, colour: lineColour) }
                if let tail = outline.tail, let kind = style.tailEnd { arrowHead(kind, at: tail.point, from: tail.from, width: lineWidth, colour: lineColour) }
            }
            if style.shadow != nil { context.endTransparencyLayer() }
            context.restoreGState()
        }
        func layoutText(_ index: Int, shown: Set<Int>?) -> DeckTextLayout? {
            guard case .text(let frame, let list, _) = slide.elements[index] else { return nil }
            return DeckText.layout(list, style: slide.styles[index], frame: rectangle(frame), scale: scale, shown: shown)
        }
        /// Draws element `index`; for text, `paragraphs` limits which paragraphs show (the others keep their place,
        /// drawn clear) and `fill` whether the box is drawn.
        func draw(_ index: Int, in context: UIGraphicsImageRendererContext, paragraphs: Set<Int>? = nil, fill drawFill: Bool = true) {
            let cg = context.cgContext
            let style = slide.styles[index]
            switch slide.elements[index] {
            case .image(let frame, _):
                guard let picture = pictures[index] else { return }
                let rect = rectangle(frame)
                cg.saveGState(); place(style, rect, in: cg, mirror: true)
                var s = style ?? SlideShapeStyle()
                s.fill = nil; s.gradient = nil
                if let shadow = s.shadow { setShadow(shadow, scale: scale, in: cg); cg.beginTransparencyLayer(auxiliaryInfo: nil) }
                cg.saveGState()
                DeckShapes.shape(s, in: rect).outline.path.addClip()
                drawPicture(picture, in: rect, crop: s.crop, alpha: s.imageAlpha)
                cg.restoreGState()
                if s.shadow != nil { cg.endTransparencyLayer() }
                s.shadow = nil
                if s.line != nil { paint(s, rect, picture: nil, in: cg) }
                cg.restoreGState()
            case .shape(let frame, let kind, let fill):
                let rect = rectangle(frame)
                if kind == "chart", let chart = slide.charts[index] { DeckChart.draw(chart, in: rect, scale: scale); return }
                if let style {
                    cg.saveGState(); place(style, rect, in: cg, mirror: true)
                    paint(style, rect, picture: pictures[index], in: cg)
                    cg.restoreGState()
                } else if !fill.isEmpty {
                    color(fill).setFill()
                    (kind == "ellipse" ? UIBezierPath(ovalIn: rect) : UIBezierPath(rect: rect)).fill()
                }
            case .text(let frame, _, let fill):
                let rect = rectangle(frame)
                if drawFill {
                    if let style {
                        cg.saveGState(); place(style, rect, in: cg, mirror: true)
                        paint(style, rect, picture: pictures[index], in: cg)
                        cg.restoreGState()
                    } else if let fill { color(fill).setFill(); cg.fill(rect) }
                }
                guard let layout = layoutText(index, shown: paragraphs) else { return }
                cg.saveGState()
                // Text turns with its shape; a vertical flip turns it upside down, a horizontal flip leaves it.
                if var turned = style {
                    if turned.flipV { turned.rotation += 180 }
                    place(turned, rect, in: cg, mirror: false)
                }
                layout.draw(in: cg)
                cg.restoreGState()
            }
        }
        /// The page area element `index` paints (box turned by its rotation, plus line, shadow and overflowing text).
        func extent(_ index: Int, paragraphs: Set<Int>?) -> CGRect {
            let element = slide.elements[index], style = slide.styles[index]
            let rect = frameOf(element)
            var bounds = rect
            if let rotation = style?.rotation, rotation != 0 {
                let t = CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: CGFloat(rotation) * .pi / 180).translatedBy(x: -rect.midX, y: -rect.midY)
                bounds = rect.applying(t)
            }
            if case .text = element, let layout = layoutText(index, shown: paragraphs) {
                var covered = layout.covered
                if let rotation = style?.rotation, rotation != 0 {
                    let t = CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: CGFloat(rotation) * .pi / 180).translatedBy(x: -rect.midX, y: -rect.midY)
                    covered = covered.applying(t)
                }
                bounds = bounds.union(covered)
            }
            var margin: CGFloat = 2
            if let style {
                if style.line != nil { margin += CGFloat(style.lineWidth) * scale * (style.headEnd != nil || style.tailEnd != nil ? 5 : 1) }
                if let s = style.shadow { margin += (CGFloat(s.distance) + CGFloat(s.blur) * 2) * scale }
            }
            return bounds.insetBy(dx: -margin, dy: -margin).integral
        }

        // Which elements (or which of their paragraphs) animations move. An effect on a group, table, chart or diagram
        // moves every element inside it; a whole-shape effect takes the whole shape.
        var unitOfShape: [Int: Int] = [:]          // animated shape id → unit
        var units: [[Int]] = []                     // elements of each unit, in drawing order
        var claimed: [Int: Int] = [:]               // element → unit
        var paragraphGroups: [Int: [ClosedRange<Int>]] = [:]
        func members(_ id: Int) -> [Int] {
            if let direct = slide.elementIDs.firstIndex(of: id) { return [direct] }
            return slide.owners.indices.filter { slide.owners[$0].contains(id) }
        }
        let effects = slide.build.all
        for effect in effects {
            let id = effect.target.shapeID
            if let range = effect.target.paragraphs, let index = slide.elementIDs.firstIndex(of: id), case .text(_, let list, _) = slide.elements[index] {
                let clamped = range.lowerBound...min(range.upperBound, max(range.lowerBound, list.count - 1))
                if !(paragraphGroups[index]?.contains(clamped) ?? false) { paragraphGroups[index, default: []].append(clamped) }
                continue
            }
            guard unitOfShape[id] == nil else { continue }
            let free = members(id).filter { claimed[$0] == nil }
            guard !free.isEmpty else { continue }
            unitOfShape[id] = units.count
            for element in free { claimed[element] = units.count }
            units.append(free)
        }
        for index in claimed.keys { paragraphGroups[index] = nil }
        // Pieces in drawing order: runs of still elements merge into one full-page picture; each animated part is
        // its own picture cropped to what it covers, so the display can move it.
        enum Item { case still(Int, Set<Int>?, Bool), layer([Int], Set<Int>?, Bool, DeckLayerKey) }
        var items: [Item] = []
        var unitPlaced = Set<Int>()
        for index in slide.elements.indices {
            if let unit = claimed[index] {
                if unitPlaced.insert(unit).inserted {
                    items.append(.layer(units[unit], nil, true, DeckLayerKey(element: units[unit][0], paragraphs: nil)))
                }
                continue
            }
            guard let groups = paragraphGroups[index], case .text(_, let list, _) = slide.elements[index] else { items.append(.still(index, nil, true)); continue }
            let moving = Set(groups.flatMap { Array($0) })
            items.append(.still(index, Set(list.indices).subtracting(moving), true))
            // Overlapping ranges: each paragraph goes to the first group that names it.
            var taken = Set<Int>()
            for group in groups {
                let own = Set(group).subtracting(taken); taken.formUnion(own)
                items.append(.layer([index], own, false, DeckLayerKey(element: index, paragraphs: group)))
            }
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        var pieces: [DeckPiece] = [], layers: [DeckLayer] = []
        var pending: [Item] = []
        func flushStill() {
            guard !pending.isEmpty || pieces.isEmpty else { return }
            let first = pieces.isEmpty
            format.opaque = first
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                if first {
                    let page = CGRect(origin: .zero, size: size)
                    color(slide.background).setFill(); context.fill(page)
                    if let gradient = slide.backgroundGradient { drawGradient(gradient, in: page, context: context.cgContext) }
                    if let data = slide.backgroundImage, let picture = downsampled(data, maxPixels: 2560) { picture.draw(in: page) }
                }
                for item in pending { if case .still(let i, let p, let f) = item { draw(i, in: context, paragraphs: p, fill: f) } }
            }
            pieces.append(.still(image)); pending = []
        }
        for item in items {
            guard case .layer(let elements, let paragraphs, let fill, let key) = item else { pending.append(item); continue }
            flushStill()
            let box = elements.map { extent($0, paragraphs: paragraphs) }.reduce(CGRect.null) { $0.union($1) }
                .intersection(CGRect(origin: .zero, size: size).insetBy(dx: -size.width, dy: -size.height)).integral
            guard !box.isNull, box.width >= 1, box.height >= 1 else { continue }
            format.opaque = false
            let image = UIGraphicsImageRenderer(size: box.size, format: format).image { context in
                context.cgContext.translateBy(x: -box.minX, y: -box.minY)
                for element in elements { draw(element, in: context, paragraphs: paragraphs, fill: fill) }
            }
            pieces.append(.layer(layers.count)); layers.append(DeckLayer(key: key, image: image, frame: box))
        }
        flushStill()
        func layerIndex(_ effect: SlideEffect) -> Int? {
            let id = effect.target.shapeID
            if let unit = unitOfShape[id] { return layers.firstIndex { $0.key.element == units[unit][0] && $0.key.paragraphs == nil } }
            guard let element = slide.elementIDs.firstIndex(of: id) else { return nil }
            if let unit = claimed[element] { return layers.firstIndex { $0.key.element == units[unit][0] && $0.key.paragraphs == nil } }
            guard let range = effect.target.paragraphs, case .text(_, let list, _) = slide.elements[element] else { return nil }
            let clamped = range.lowerBound...min(range.upperBound, max(range.lowerBound, list.count - 1))
            return layers.firstIndex { $0.key.element == element && $0.key.paragraphs == clamped }
        }
        func steps(_ list: [SlideEffect]) -> [DeckStep] { list.compactMap { e in layerIndex(e).map { DeckStep(layer: $0, effect: e) } } }
        let clicks = slide.build.clicks.map(steps).filter { !$0.isEmpty }
        let page = DeckPage(size: size, background: color(slide.background), pieces: pieces, layers: layers,
                            entry: steps(slide.build.entry), clicks: clicks, transition: slide.transition)
        return Result(page: page, warnings: Array(Set(warnings)).sorted())
    }

    /// The outline of a DrawingML shape (kept for callers that only need the path).
    static func path(_ style: SlideShapeStyle, in r: CGRect) -> UIBezierPath { DeckShapes.outline(style, in: r).path }

    private static func setShadow(_ shadow: SlideShadow, scale: CGFloat, in context: CGContext) {
        let distance = CGFloat(shadow.distance) * scale, angle = CGFloat(shadow.direction) * .pi / 180
        context.setShadow(offset: CGSize(width: cos(angle) * distance, height: sin(angle) * distance),
                          blur: CGFloat(shadow.blur) * scale, color: color(shadow.color).cgColor)
    }
    /// A picture stretched over its box after cropping (negative crops leave a margin).
    private static func drawPicture(_ picture: UIImage, in rect: CGRect, crop: SlideCrop, alpha: Double) {
        let fullW = rect.width / CGFloat(max(0.01, 1 - crop.left - crop.right))
        let fullH = rect.height / CGFloat(max(0.01, 1 - crop.top - crop.bottom))
        let target = CGRect(x: rect.minX - CGFloat(crop.left) * fullW, y: rect.minY - CGFloat(crop.top) * fullH, width: fullW, height: fullH)
        picture.draw(in: target, blendMode: .normal, alpha: CGFloat(alpha))
    }
    private static func drawGradient(_ gradient: SlideGradient, in rect: CGRect, context: CGContext) {
        let colours = gradient.stops.map { color($0.color).cgColor } as CFArray
        var locations = gradient.stops.map { CGFloat(max(0, min(1, $0.position))) }
        if locations.count == 1 { locations = [0] }
        guard let cg = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colours, locations: locations) else { return }
        if gradient.radial {
            let centre = CGPoint(x: rect.midX, y: rect.midY)
            context.drawRadialGradient(cg, startCenter: centre, startRadius: 0, endCenter: centre,
                                       endRadius: hypot(rect.width, rect.height) / 2, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            let a = CGFloat(gradient.angle) * .pi / 180
            let half = abs(rect.width / 2 * cos(a)) + abs(rect.height / 2 * sin(a))
            let d = CGPoint(x: cos(a) * half, y: sin(a) * half)
            context.drawLinearGradient(cg, start: CGPoint(x: rect.midX - d.x, y: rect.midY - d.y), end: CGPoint(x: rect.midX + d.x, y: rect.midY + d.y),
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }
    /// An arrow head (`triangle`, `arrow`, `stealth`, `oval`, `diamond`) at `point`, pointing away from `from`.
    private static func arrowHead(_ kind: String, at point: CGPoint, from: CGPoint, width: CGFloat, colour: UIColor) {
        let angle = atan2(point.y - from.y, point.x - from.x)
        let length = max(6, width * 3.2), half = max(4, width * 2)
        func rotated(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: point.x + x * cos(angle) - y * sin(angle), y: point.y + x * sin(angle) + y * cos(angle))
        }
        let path = UIBezierPath()
        switch kind {
        case "oval": path.append(UIBezierPath(ovalIn: CGRect(x: point.x - half, y: point.y - half, width: half * 2, height: half * 2))); path.fill()
        case "diamond":
            path.move(to: rotated(half, 0)); path.addLine(to: rotated(0, half)); path.addLine(to: rotated(-half, 0)); path.addLine(to: rotated(0, -half)); path.close(); path.fill()
        case "arrow":
            path.move(to: rotated(-length, -half)); path.addLine(to: point); path.addLine(to: rotated(-length, half))
            colour.setStroke(); path.lineWidth = width; path.lineJoinStyle = .miter; path.stroke()
        case "stealth":
            path.move(to: point); path.addLine(to: rotated(-length, -half)); path.addLine(to: rotated(-length * 0.65, 0)); path.addLine(to: rotated(-length, half)); path.close(); path.fill()
        default:
            path.move(to: point); path.addLine(to: rotated(-length, -half)); path.addLine(to: rotated(-length, half)); path.close(); path.fill()
        }
    }

    private static func downsampled(_ data: Data, maxPixels: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0 else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: Int(maxPixels)]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
    /// RRGGBB or RRGGBBAA.
    static func color(_ hex: String) -> UIColor {
        let value = UInt64(hex, radix: 16) ?? 0
        if hex.count == 8 {
            return UIColor(red: CGFloat((value >> 24) & 255) / 255, green: CGFloat((value >> 16) & 255) / 255,
                           blue: CGFloat((value >> 8) & 255) / 255, alpha: CGFloat(value & 255) / 255)
        }
        return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                       green: CGFloat((value >> 8) & 255) / 255,
                       blue: CGFloat(value & 255) / 255, alpha: 1)
    }
}
