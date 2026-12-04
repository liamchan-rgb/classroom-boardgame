import Foundation

/// Reads a chart part (`c:chartSpace`) into its cached categories and values, enough to draw a simple chart.
enum PPTXChart {
    static func read(_ root: XMLNode, palette: SlidePalette) -> SlideChart? {
        guard let plot = root.first("plotArea") else { return nil }
        let kinds = ["barChart", "bar3DChart", "lineChart", "line3DChart", "areaChart", "area3DChart", "pieChart", "pie3DChart",
                     "doughnutChart", "ofPieChart", "scatterChart", "radarChart", "bubbleChart"]
        guard let chart = plot.children.first(where: { kinds.contains($0.name) }) else { return nil }
        var kind: String
        switch chart.name {
        case "barChart", "bar3DChart": kind = chart.child("barDir")?.attributes["val"] == "bar" ? "bar" : "column"
        case "lineChart", "line3DChart": kind = "line"
        case "areaChart", "area3DChart": kind = "area"
        case "pieChart", "pie3DChart", "ofPieChart": kind = "pie"
        case "doughnutChart": kind = "doughnut"
        case "scatterChart", "bubbleChart": kind = "scatter"
        default: kind = "radar"
        }
        func cache(_ node: XMLNode?) -> [String] {
            guard let node else { return [] }
            guard let c = node.first("strCache") ?? node.first("numCache") ?? node.first("multiLvlStrCache") else { return [] }
            let count = Int(c.child("ptCount")?.attributes["val"] ?? "") ?? 0
            var values = Array(repeating: "", count: max(0, min(count, 1000)))
            for pt in c.descendants("pt") {
                guard let i = Int(pt.attributes["idx"] ?? ""), i >= 0, i < 1000 else { continue }
                if i >= values.count { values += Array(repeating: "", count: i - values.count + 1) }
                if values[i].isEmpty { values[i] = pt.child("v")?.text ?? "" }
            }
            return values
        }
        var categories: [String] = []
        var series: [SlideChart.Series] = []
        for (index, ser) in chart.children.filter({ $0.name == "ser" }).enumerated() {
            let name = cache(ser.child("tx")).first ?? ser.child("tx")?.first("v")?.text ?? "系列\(index + 1)"
            let values = cache(ser.child("val") ?? ser.child("yVal")).map { Double($0) ?? 0 }
            if categories.isEmpty { categories = cache(ser.child("cat") ?? ser.child("xVal")) }
            var colour = palette.solid(ser.child("spPr"))
            if colour == nil, kind == "line" || kind == "scatter" || kind == "radar" { colour = palette.solid(ser.child("spPr")?.child("ln")) }
            var points: [Int: String] = [:]
            for dPt in ser.children where dPt.name == "dPt" {
                if let i = Int(dPt.child("idx")?.attributes["val"] ?? ""), let c = palette.solid(dPt.child("spPr")) { points[i] = c }
            }
            series.append(SlideChart.Series(name: name, values: values, color: colour, pointColors: points))
        }
        guard !series.isEmpty else { return nil }
        if categories.isEmpty { categories = (1...max(1, series.map(\.values.count).max() ?? 1)).map(String.init) }
        var result = SlideChart(kind: kind, categories: categories, series: series)
        result.grouping = chart.child("grouping")?.attributes["val"] ?? "clustered"
        if kind == "pie" || kind == "doughnut" { result.grouping = "clustered" }
        if let title = root.child("chart")?.child("title") {
            let text = title.descendants("t").map(\.text).joined()
            result.title = text.isEmpty ? (series.count == 1 ? series[0].name : nil) : text
        }
        if root.child("chart")?.child("autoTitleDeleted")?.attributes["val"] == "1" { result.title = nil }
        if let legend = root.child("chart")?.child("legend") { result.legend = legend.child("legendPos")?.attributes["val"] ?? "r" }
        result.showValues = chart.first("dLbls")?.child("showVal")?.attributes["val"] == "1"
        result.palette = (1...6).compactMap { palette.scheme["accent\($0)"] }
        result.textColor = palette.scheme[palette.map["tx1"] ?? "dk1"] ?? "404040"
        return result
    }
}
