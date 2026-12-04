import UIKit
import ClassroomProbeCore

/// Draws a chart from its saved data: bars / columns (clustered, stacked, 100%), lines, areas, pies, doughnuts,
/// scatter and radar, with title, axis labels, value labels and a legend.
enum DeckChart {
    static func draw(_ chart: SlideChart, in frame: CGRect, scale: CGFloat) {
        guard frame.width > 4, frame.height > 4 else { return }
        let text = DeckRenderer.color(chart.textColor)
        let fontSize = max(8, min(frame.height, frame.width) * 0.045)
        let font = UIFont(name: "PingFang SC", size: fontSize) ?? .systemFont(ofSize: fontSize)
        func colour(_ series: Int, point: Int? = nil) -> UIColor {
            if let point, let c = chart.series[series].pointColors[point] { return DeckRenderer.color(c) }
            if (chart.kind == "pie" || chart.kind == "doughnut"), let point {
                let palette = chart.palette.isEmpty ? ["4472C4", "ED7D31", "A5A5A5", "FFC000", "5B9BD5", "70AD47"] : chart.palette
                return shaded(palette[point % palette.count], round: point / palette.count)
            }
            if let c = chart.series[series].color { return DeckRenderer.color(c) }
            let palette = chart.palette.isEmpty ? ["4472C4", "ED7D31", "A5A5A5", "FFC000", "5B9BD5", "70AD47"] : chart.palette
            return shaded(palette[series % palette.count], round: series / palette.count)
        }
        func label(_ string: String, at point: CGPoint, align: NSTextAlignment = .center, size: CGFloat? = nil, bold: Bool = false, maxWidth: CGFloat = 400) {
            let f = bold ? UIFont.boldSystemFont(ofSize: size ?? fontSize) : (size.map { font.withSize($0) } ?? font)
            let a: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: text]
            let s = NSAttributedString(string: string, attributes: a)
            let m = s.boundingRect(with: CGSize(width: maxWidth, height: 200), options: [.usesLineFragmentOrigin], context: nil)
            let x = align == .center ? point.x - m.width / 2 : align == .right ? point.x - m.width : point.x
            s.draw(with: CGRect(x: x, y: point.y - m.height / 2, width: m.width + 1, height: m.height + 1), options: [.usesLineFragmentOrigin], context: nil)
        }
        var area = frame.insetBy(dx: frame.width * 0.03, dy: frame.height * 0.04)
        if let title = chart.title, !title.isEmpty {
            label(title, at: CGPoint(x: area.midX, y: area.minY + fontSize * 0.9), size: fontSize * 1.35, bold: true, maxWidth: area.width)
            area.origin.y += fontSize * 2.2; area.size.height -= fontSize * 2.2
        }
        let round = chart.kind == "pie" || chart.kind == "doughnut"
        let names = round ? chart.categories : chart.series.map(\.name)
        if let legend = chart.legend, !names.isEmpty {
            // Legend entries: a colour chip and the name, along the side the chart asks for.
            let entries = names.enumerated().map { ($0.offset, $0.element) }
            let chip = fontSize * 0.8
            if legend == "r" || legend == "l" {
                let width = min(area.width * 0.3, (names.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 40) + chip * 2.5)
                let x = legend == "r" ? area.maxX - width : area.minX
                let rowHeight = fontSize * 1.5
                var y = area.midY - CGFloat(entries.count) * rowHeight / 2
                for (i, name) in entries {
                    colour(round ? 0 : i, point: round ? i : nil).setFill()
                    UIBezierPath(rect: CGRect(x: x, y: y + rowHeight / 2 - chip / 2, width: chip, height: chip)).fill()
                    label(name, at: CGPoint(x: x + chip * 1.5, y: y + rowHeight / 2), align: .left, maxWidth: width - chip * 1.5)
                    y += rowHeight
                }
                if legend == "r" { area.size.width -= width + fontSize } else { area.origin.x += width + fontSize; area.size.width -= width + fontSize }
            } else {
                let widths = names.map { ($0 as NSString).size(withAttributes: [.font: font]).width + chip * 2.5 }
                let total = widths.reduce(0, +)
                let y = legend == "t" ? area.minY + fontSize : area.maxY - fontSize
                var x = area.midX - total / 2
                for (i, name) in entries {
                    colour(round ? 0 : i, point: round ? i : nil).setFill()
                    UIBezierPath(rect: CGRect(x: x, y: y - chip / 2, width: chip, height: chip)).fill()
                    label(name, at: CGPoint(x: x + chip * 1.4, y: y), align: .left)
                    x += widths[i]
                }
                if legend == "t" { area.origin.y += fontSize * 2.2 }
                area.size.height -= fontSize * 2.2
            }
        }
        guard area.width > 10, area.height > 10 else { return }
        switch chart.kind {
        case "pie", "doughnut": pie(chart, in: area, colour: colour, label: label, fontSize: fontSize)
        case "radar": radar(chart, in: area, colour: colour, label: label)
        default: axes(chart, in: area, colour: colour, label: label, fontSize: fontSize, text: text)
        }
    }

    private static func shaded(_ hex: String, round: Int) -> UIColor {
        let c = DeckRenderer.color(hex)
        guard round > 0 else { return c }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return UIColor(hue: h, saturation: s, brightness: max(0.2, b - 0.2 * CGFloat(round)), alpha: a)
    }

    private static func pie(_ chart: SlideChart, in area: CGRect, colour: (Int, Int?) -> UIColor,
                            label: (String, CGPoint, NSTextAlignment, CGFloat?, Bool, CGFloat) -> Void, fontSize: CGFloat) {
        let values = (chart.series.first?.values ?? []).map { max(0, $0) }
        let total = values.reduce(0, +)
        guard total > 0 else { return }
        let radius = min(area.width, area.height) / 2 * 0.92
        let centre = CGPoint(x: area.midX, y: area.midY)
        var angle = -CGFloat.pi / 2
        for (i, v) in values.enumerated() where v > 0 {
            let sweep = CGFloat(v / total) * 2 * .pi
            let path = UIBezierPath()
            path.move(to: centre)
            path.addArc(withCenter: centre, radius: radius, startAngle: angle, endAngle: angle + sweep, clockwise: true)
            path.close()
            colour(0, i).setFill(); path.fill()
            UIColor.white.setStroke(); path.lineWidth = max(1, radius * 0.01); path.stroke()
            if chart.showValues {
                let mid = angle + sweep / 2, at = radius * (chart.kind == "doughnut" ? 0.75 : 0.62)
                label(format(v), CGPoint(x: centre.x + cos(mid) * at, y: centre.y + sin(mid) * at), .center, nil, true, 200)
            }
            angle += sweep
        }
        if chart.kind == "doughnut" {
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: centre.x - radius * 0.5, y: centre.y - radius * 0.5, width: radius, height: radius)).fill()
        }
    }

    private static func radar(_ chart: SlideChart, in area: CGRect, colour: (Int, Int?) -> UIColor,
                              label: (String, CGPoint, NSTextAlignment, CGFloat?, Bool, CGFloat) -> Void) {
        let n = max(3, chart.categories.count)
        let top = max(1e-9, chart.series.flatMap(\.values).max() ?? 1)
        let radius = min(area.width, area.height) / 2 * 0.8, centre = CGPoint(x: area.midX, y: area.midY)
        func point(_ i: Int, _ share: CGFloat) -> CGPoint {
            let a = -CGFloat.pi / 2 + CGFloat(i) * 2 * .pi / CGFloat(n)
            return CGPoint(x: centre.x + cos(a) * radius * share, y: centre.y + sin(a) * radius * share)
        }
        UIColor(white: 0.85, alpha: 1).setStroke()
        for ring in 1...4 {
            let path = UIBezierPath(); path.move(to: point(0, CGFloat(ring) / 4))
            for i in 1..<n { path.addLine(to: point(i, CGFloat(ring) / 4)) }
            path.close(); path.lineWidth = 1; path.stroke()
        }
        for (i, name) in chart.categories.enumerated() { label(name, point(i, 1.12), .center, nil, false, 160) }
        for (s, series) in chart.series.enumerated() {
            let path = UIBezierPath()
            for (i, v) in series.values.prefix(n).enumerated() {
                let p = point(i, CGFloat(max(0, v) / top))
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.close(); colour(s, nil).setStroke(); path.lineWidth = 2; path.stroke()
        }
    }

    private static func axes(_ chart: SlideChart, in full: CGRect, colour: (Int, Int?) -> UIColor,
                             label: (String, CGPoint, NSTextAlignment, CGFloat?, Bool, CGFloat) -> Void, fontSize: CGFloat, text: UIColor) {
        let horizontal = chart.kind == "bar"
        let stacked = chart.grouping == "stacked" || chart.grouping == "percentStacked"
        let percent = chart.grouping == "percentStacked"
        let count = max(1, chart.categories.count)
        // Value range.
        var low = 0.0, high = 0.0
        for c in 0..<count {
            if stacked {
                let column = chart.series.map { $0.values.indices.contains(c) ? $0.values[c] : 0 }
                let pos = column.filter { $0 > 0 }.reduce(0, +), neg = column.filter { $0 < 0 }.reduce(0, +)
                let sum = column.map(abs).reduce(0, +)
                high = max(high, percent ? (sum > 0 ? pos / sum : 0) : pos); low = min(low, percent ? (sum > 0 ? neg / sum : 0) : neg)
            } else {
                for s in chart.series where s.values.indices.contains(c) { high = max(high, s.values[c]); low = min(low, s.values[c]) }
            }
        }
        if chart.kind == "scatter" { low = min(0, chart.series.flatMap(\.values).min() ?? 0) }
        if high == low { high = low + 1 }
        let step = niceStep((high - low) / 5)
        high = (high / step).rounded(.up) * step; low = (low / step).rounded(.down) * step
        // Plot area leaves room for value labels and category labels.
        let valueLabelWidth = fontSize * 3.2
        var plot = full
        if horizontal {
            let longest = chart.categories.map { ($0 as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: fontSize)]).width }.max() ?? 30
            let left = min(full.width * 0.3, longest + fontSize)
            plot = CGRect(x: full.minX + left, y: full.minY, width: full.width - left - fontSize, height: full.height - fontSize * 1.8)
        } else {
            plot = CGRect(x: full.minX + valueLabelWidth, y: full.minY + fontSize * 0.6, width: full.width - valueLabelWidth - fontSize * 0.5, height: full.height - fontSize * 2.6)
        }
        guard plot.width > 4, plot.height > 4 else { return }
        func valuePosition(_ v: Double) -> CGFloat {
            let share = CGFloat((v - low) / (high - low))
            return horizontal ? plot.minX + share * plot.width : plot.maxY - share * plot.height
        }
        // Gridlines and value labels.
        var v = low
        while v <= high + step / 2 {
            let at = valuePosition(v)
            let grid = UIBezierPath()
            if horizontal { grid.move(to: CGPoint(x: at, y: plot.minY)); grid.addLine(to: CGPoint(x: at, y: plot.maxY)) }
            else { grid.move(to: CGPoint(x: plot.minX, y: at)); grid.addLine(to: CGPoint(x: plot.maxX, y: at)) }
            UIColor(white: 0.85, alpha: 1).setStroke(); grid.lineWidth = 1; grid.stroke()
            let text = percent ? "\(Int((v * 100).rounded()))%" : format(v)
            if horizontal { label(text, CGPoint(x: at, y: plot.maxY + fontSize * 0.9), .center, nil, false, 120) }
            else { label(text, CGPoint(x: plot.minX - fontSize * 0.4, y: at), .right, nil, false, valueLabelWidth) }
            v += step
        }
        // Axis line and category labels.
        let band = (horizontal ? plot.height : plot.width) / CGFloat(count)
        text.withAlphaComponent(0.5).setStroke()
        let axis = UIBezierPath()
        if horizontal { axis.move(to: CGPoint(x: valuePosition(0), y: plot.minY)); axis.addLine(to: CGPoint(x: valuePosition(0), y: plot.maxY)) }
        else { axis.move(to: CGPoint(x: plot.minX, y: valuePosition(0))); axis.addLine(to: CGPoint(x: plot.maxX, y: valuePosition(0))) }
        axis.lineWidth = 1; axis.stroke()
        for (c, name) in chart.categories.enumerated() {
            if horizontal { label(name, CGPoint(x: plot.minX - fontSize * 0.4, y: plot.minY + band * (CGFloat(c) + 0.5)), .right, nil, false, plot.minX - full.minX) }
            else { label(name, CGPoint(x: plot.minX + band * (CGFloat(c) + 0.5), y: plot.maxY + fontSize * 0.9), .center, nil, false, max(band, fontSize * 4)) }
        }
        switch chart.kind {
        case "bar", "column":
            let seriesCount = chart.series.count
            let groupWidth = band * 0.7
            let barWidth = stacked ? groupWidth : groupWidth / CGFloat(max(1, seriesCount))
            for c in 0..<count {
                var positive = 0.0, negative = 0.0
                let sum = chart.series.map { $0.values.indices.contains(c) ? abs($0.values[c]) : 0 }.reduce(0, +)
                for (s, series) in chart.series.enumerated() {
                    guard series.values.indices.contains(c) else { continue }
                    var value = series.values[c]
                    if percent { value = sum > 0 ? value / sum : 0 }
                    let from: Double, to: Double
                    if stacked {
                        if value >= 0 { from = positive; positive += value; to = positive } else { from = negative; negative += value; to = negative }
                    } else { from = 0; to = value }
                    let a = valuePosition(from), b = valuePosition(to)
                    let offset = band * CGFloat(c) + (band - groupWidth) / 2 + (stacked ? 0 : barWidth * CGFloat(s))
                    let rect = horizontal
                        ? CGRect(x: min(a, b), y: plot.minY + offset, width: abs(b - a), height: barWidth)
                        : CGRect(x: plot.minX + offset, y: min(a, b), width: barWidth, height: abs(b - a))
                    colour(s, series.pointColors[c] != nil ? c : nil).setFill()
                    UIBezierPath(rect: rect).fill()
                    if chart.showValues {
                        let at = horizontal ? CGPoint(x: rect.maxX + fontSize * 1.2, y: rect.midY) : CGPoint(x: rect.midX, y: rect.minY - fontSize * 0.7)
                        label(format(series.values[c]), stacked ? CGPoint(x: rect.midX, y: rect.midY) : at, .center, nil, false, 100)
                    }
                }
            }
        case "line", "area", "scatter":
            for (s, series) in chart.series.enumerated() {
                let points = series.values.prefix(count).enumerated().map { CGPoint(x: plot.minX + band * (CGFloat($0.offset) + 0.5), y: valuePosition($0.element)) }
                guard !points.isEmpty else { continue }
                let path = UIBezierPath(); path.move(to: points[0]); points.dropFirst().forEach { path.addLine(to: $0) }
                if chart.kind == "area" {
                    let fill = UIBezierPath(cgPath: path.cgPath)
                    fill.addLine(to: CGPoint(x: points[points.count - 1].x, y: valuePosition(max(low, 0))))
                    fill.addLine(to: CGPoint(x: points[0].x, y: valuePosition(max(low, 0)))); fill.close()
                    colour(s, nil).withAlphaComponent(0.75).setFill(); fill.fill()
                } else if chart.kind == "line" {
                    colour(s, nil).setStroke(); path.lineWidth = max(2, fontSize * 0.2); path.lineJoinStyle = .round; path.stroke()
                }
                for p in points where chart.kind != "area" {
                    colour(s, nil).setFill()
                    UIBezierPath(ovalIn: CGRect(x: p.x - fontSize * 0.25, y: p.y - fontSize * 0.25, width: fontSize * 0.5, height: fontSize * 0.5)).fill()
                }
                if chart.showValues { for (i, p) in points.enumerated() { label(format(series.values[i]), CGPoint(x: p.x, y: p.y - fontSize * 0.9), .center, nil, false, 100) } }
            }
        default: break
        }
    }

    private static func niceStep(_ raw: Double) -> Double {
        guard raw > 0, raw.isFinite else { return 1 }
        let power = pow(10, floor(log10(raw)))
        let unit = raw / power
        return (unit <= 1 ? 1 : unit <= 2 ? 2 : unit <= 5 ? 5 : 10) * power
    }
    private static func format(_ v: Double) -> String {
        if v == v.rounded() && abs(v) < 1e12 { return String(Int(v)) }
        return String(format: abs(v) < 1 ? "%.2f" : "%.1f", v)
    }
}
