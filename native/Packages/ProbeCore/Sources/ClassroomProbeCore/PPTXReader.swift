import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import ZIPFoundation

public struct SlideRect {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
}

public struct SlideRun {
    public var text: String
    public var points: Double
    /// The Latin typeface; `eastAsianFont` is used for Chinese/Japanese/Korean characters.
    public var fontName: String?
    public var bold: Bool
    public var italic: Bool
    /// RRGGBB, or RRGGBBAA when see-through.
    public var color: String
    public var eastAsianFont: String? = nil
    public var underline = false
    public var strike = false
    /// Superscript (> 0) / subscript (< 0) as a share of the font size.
    public var baseline: Double = 0
    /// Extra letter spacing in points.
    public var spacing: Double = 0
    public var caps = false
    public var highlight: String? = nil
    /// Text outline colour and width (EMU).
    public var outline: String? = nil
    public var outlineWidth: Double = 0
    public var shadow: SlideShadow? = nil
}

public struct SlideParagraph {
    public var runs: [SlideRun]
    public var alignment: String
    public var lineSpacing: SlideSpacing? = nil
    public var spaceBefore: SlideSpacing? = nil
    public var spaceAfter: SlideSpacing? = nil
    /// Left margin and first-line indent in EMU (indent is usually negative for a hanging bullet).
    public var marginLeft: Double = 0
    public var indent: Double = 0
    public var bullet: SlideBullet? = nil
    /// Font size (points) an empty paragraph keeps its line at.
    public var endPoints: Double = 18
}

public enum SlideElement {
    case text(SlideRect, [SlideParagraph], fill: String?)
    case image(SlideRect, Data)
    case shape(SlideRect, kind: String, fill: String)
}

/// A font the deck carries inside it (`ppt/fonts`), unwrapped to TrueType/OpenType data.
public struct SlideEmbeddedFont {
    public var typeface: String
    public var bold: Bool
    public var italic: Bool
    public var data: Data
}

public struct ParsedSlide {
    public var partName: String
    public var width: Double
    public var height: Double
    public var background: String
    public var elements: [SlideElement]
    public var notes: String
    public var warnings: [String]
    public var plainText: String
    /// `cNvPr id` of each element (same order as `elements`), which animations refer to.
    public var elementIDs: [Int] = []
    public var build = SlideBuild()
    public var transition: PageTransitionEffect?
    /// Box styles by element index (geometry, fill, line, text anchor and insets).
    public var styles: [Int: SlideShapeStyle] = [:]
    /// A picture background (from the slide, layout or master), drawn over `background`.
    public var backgroundImage: Data?
    public var backgroundGradient: SlideGradient?
    /// The ids of the groups / tables / diagrams each element sits in, outermost first (animations may target these).
    public var owners: [[Int]] = []
    /// Charts by element index (the element is a `chart` shape holding the chart's box).
    public var charts: [Int: SlideChart] = [:]
}

public struct ParsedDeck {
    public var slides: [ParsedSlide]
    public var fonts: [SlideEmbeddedFont] = []
}

final class XMLNode {
    let name: String
    let attributes: [String: String]
    var children: [XMLNode] = []
    var text = ""
    init(name: String, attributes: [String: String]) {
        self.name = name.split(separator: ":").last.map(String.init) ?? name
        self.attributes = attributes
    }
    func descendants(_ name: String) -> [XMLNode] {
        (self.name == name ? [self] : []) + children.flatMap { $0.descendants(name) }
    }
    func first(_ name: String) -> XMLNode? { descendants(name).first }
    func attribute(_ name: String) -> String? {
        attributes[name] ?? attributes.first(where: { $0.key.hasSuffix(":" + name) })?.value
    }
    func paragraphText() -> String {
        if name == "t" { return text }
        if name == "br" { return "\n" }
        return children.map { $0.paragraphText() }.joined()
    }
    /// A notes paragraph with its run formatting kept as light markup: **bold** and __underline__
    /// (adjacent runs with the same style are merged so the markers do not pile up).
    func formattedParagraphText() -> String {
        var segments: [(text: String, bold: Bool, underline: Bool)] = []
        for child in children {
            switch child.name {
            case "r", "fld":
                let props = child.children.first { $0.name == "rPr" }?.attributes ?? [:]
                let bold = ["1", "true"].contains(props["b"] ?? "")
                let underline = (props["u"].map { $0 != "none" }) ?? false
                let text = child.children.filter { $0.name == "t" }.map(\.text).joined()
                guard !text.isEmpty else { continue }
                if let last = segments.last, last.bold == bold, last.underline == underline { segments[segments.count - 1].text += text }
                else { segments.append((text, bold, underline)) }
            case "br": segments.append(("\n", false, false))
            default: continue
            }
        }
        return segments.map { s in
            // Keep the spaces outside the markers, so "**word** " stays well formed.
            let core = s.text.trimmingCharacters(in: .whitespaces)
            guard (s.bold || s.underline), !core.isEmpty else { return s.text }
            let lead = String(s.text.prefix { $0 == " " }), trail = String(String(s.text.reversed()).prefix { $0 == " " })
            var marked = core
            if s.bold { marked = "**" + marked + "**" }
            if s.underline { marked = "__" + marked + "__" }
            return lead + marked + trail
        }.joined()
    }
}

final class XMLTree: NSObject, XMLParserDelegate {
    var root: XMLNode?
    private var stack: [XMLNode] = []
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        let node = XMLNode(name: qualifiedName ?? name, attributes: attributes)
        if let parent = stack.last { parent.children.append(node) } else { root = node }
        stack.append(node)
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { stack.last?.text += string }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if !stack.isEmpty { stack.removeLast() }
    }
    static func read(_ data: Data, part: String) throws -> XMLNode {
        let probe = String(decoding: data.filter { $0 != 0 }, as: UTF8.self).uppercased()
        guard !probe.contains("<!DOCTYPE"), !probe.contains("<!ENTITY") else {
            throw ProbeError("不支持DTD或XML实体：\(part)")
        }
        let delegate = XMLTree()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), let root = delegate.root else {
            throw ProbeError("XML解析失败：\(part)，\(parser.parserError?.localizedDescription ?? "空XML")")
        }
        return root
    }
}

/// Size limits for classroom decks (photo-heavy lesson slides are often well over 32 MiB).
public enum PPTXLimits {
    public static let fileBytes = 150 * 1024 * 1024
    public static let partBytes = 64 * 1024 * 1024
    public static let totalBytes: UInt64 = 512 * 1024 * 1024
    public static let slides = 300
    /// A JSON backup carries the deck base64-encoded.
    public static let backupBytes = 220 * 1024 * 1024
    public static var fileLabel: String { "\(fileBytes / 1024 / 1024) MiB" }
}

public enum PPTXReader {
    private struct Relationship {
        var kind: String
        var target: String
        var external: Bool
    }
    /// A slide, layout, master or diagram drawing part with its relationships (for pictures).
    private struct Part {
        var root: XMLNode
        var links: [String: Relationship]
    }
    /// Maps a group's child coordinates onto the page. Each step is one group level (innermost last): scale and
    /// offset into the parent, then the group's own rotation and flips about its centre.
    struct GroupPlacement {
        struct Step {
            var ox = 0.0, oy = 0.0, sx = 1.0, sy = 1.0
            var rotation = 0.0, flipH = false, flipV = false, cx = 0.0, cy = 0.0
        }
        var steps: [Step] = []
        /// Back-compatible single-level view (tests and callers that only translate/scale).
        var offsetX: Double { steps.first?.ox ?? 0 }
        func apply(_ r: SlideRect) -> SlideRect { place(r).rect }
        /// The rect on the page, plus the rotation and flips the enclosing groups add.
        func place(_ r: SlideRect) -> (rect: SlideRect, rotation: Double, flipH: Bool, flipV: Bool) {
            var cx = r.x + r.width / 2, cy = r.y + r.height / 2, w = r.width, h = r.height
            var rotation = 0.0, flipH = false, flipV = false
            for step in steps.reversed() {
                cx = step.ox + cx * step.sx; cy = step.oy + cy * step.sy; w *= step.sx; h *= step.sy
                if step.flipH { cx = 2 * step.cx - cx; flipH.toggle(); rotation = -rotation }
                if step.flipV { cy = 2 * step.cy - cy; flipV.toggle(); rotation = -rotation }
                if step.rotation != 0 {
                    let a = step.rotation * .pi / 180, dx = cx - step.cx, dy = cy - step.cy
                    cx = step.cx + dx * cos(a) - dy * sin(a); cy = step.cy + dx * sin(a) + dy * cos(a)
                    rotation += step.rotation
                }
            }
            return (SlideRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h), rotation, flipH, flipV)
        }
        func entering(_ transform: XMLNode?) -> GroupPlacement {
            func value(_ child: String, _ key: String) -> Double? { Double(transform?.child(child)?.attributes[key] ?? "") }
            guard let x = value("off", "x"), let y = value("off", "y"), let cx = value("ext", "cx"), let cy = value("ext", "cy") else { return self }
            let chX = value("chOff", "x") ?? x, chY = value("chOff", "y") ?? y
            let chCX = value("chExt", "cx") ?? cx, chCY = value("chExt", "cy") ?? cy
            let sx = chCX > 0 ? cx / chCX : 1, sy = chCY > 0 ? cy / chCY : 1
            var step = Step(ox: x - chX * sx, oy: y - chY * sy, sx: sx, sy: sy)
            step.rotation = (Double(transform?.attributes["rot"] ?? "") ?? 0) / 60000
            step.flipH = transform?.attributes["flipH"] == "1"; step.flipV = transform?.attributes["flipV"] == "1"
            step.cx = x + cx / 2; step.cy = y + cy / 2
            var copy = self; copy.steps.append(step); return copy
        }
        /// A diagram drawing or similar child space placed at `rect` without scaling.
        func translated(by rect: SlideRect) -> GroupPlacement {
            var copy = self; copy.steps.append(Step(ox: rect.x, oy: rect.y)); return copy
        }
    }
    /// The cover picture PowerPoint stores in the file (docProps/thumbnail.*), for the deck list; nil if absent.
    public static func thumbnail(_ source: Data) -> Data? {
        guard let archive = try? Archive(data: source, accessMode: .read) else { return nil }
        for name in ["docProps/thumbnail.jpeg", "docProps/thumbnail.jpg", "docProps/thumbnail.png"] {
            guard let entry = archive[name], entry.type == .file, entry.uncompressedSize <= 4_000_000 else { continue }
            var result = Data()
            if (try? archive.extract(entry, consumer: { result.append($0) })) != nil, !result.isEmpty { return result }
        }
        return nil
    }
    /// `progress(done, total)` is called after each slide is read (from the calling thread).
    public static func read(_ source: Data, progress: ((Int, Int) -> Void)? = nil) throws -> ParsedDeck {
        guard source.count <= PPTXLimits.fileBytes else { throw ProbeError("PPTX超过\(PPTXLimits.fileLabel)，请压缩图片后再导入。") }
        let archive = try Archive(data: source, accessMode: .read)
        let entries = Array(archive)
        let names = entries.map(\.path)
        guard entries.count <= 10_000, Set(names).count == names.count,
              entries.allSatisfy({ UInt64($0.uncompressedSize) <= UInt64(PPTXLimits.partBytes) }),
              entries.reduce(UInt64(0), { $0 + UInt64($1.uncompressedSize) }) <= PPTXLimits.totalBytes else {
            throw ProbeError("PPTX解压大小超限或包含重复部件。")
        }
        func bytes(_ name: String) throws -> Data {
            guard let entry = archive[name], entry.type == .file else { throw ProbeError("PPTX缺少部件：\(name)") }
            var result = Data()
            let checksum = try archive.extract(entry, consumer: { chunk in
                guard result.count + chunk.count <= PPTXLimits.partBytes else { throw ProbeError("PPTX部件解压超限：\(name)") }
                result.append(chunk)
            })
            guard checksum == entry.checksum, result.count == Int(entry.uncompressedSize) else {
                throw ProbeError("PPTX部件校验失败：\(name)")
            }
            return result
        }
        func xml(_ name: String) throws -> XMLNode { try XMLTree.read(bytes(name), part: name) }
        func relationships(_ owner: String) throws -> [String: Relationship] {
            let file = (owner as NSString).lastPathComponent
            let directory = (owner as NSString).deletingLastPathComponent
            let name = directory + "/_rels/" + file + ".rels"
            guard archive[name] != nil else { return [:] }
            var result: [String: Relationship] = [:]
            for node in try xml(name).descendants("Relationship") {
                guard let id = node.attributes["Id"], let rawTarget = node.attributes["Target"],
                      result[id] == nil else { throw ProbeError("无效部件关系：\(name)") }
                let external = node.attributes["TargetMode"] == "External"
                let kind = (node.attributes["Type"] ?? "").split(separator: "/").last.map(String.init) ?? ""
                let target = external ? rawTarget : try resolve(owner: owner, target: rawTarget)
                result[id] = Relationship(kind: kind, target: target, external: external)
            }
            return result
        }
        let presentationName = "ppt/presentation.xml"
        let presentation = try xml(presentationName)
        let links = try relationships(presentationName)
        guard let size = presentation.first("sldSz"),
              let width = Double(size.attributes["cx"] ?? ""),
              let height = Double(size.attributes["cy"] ?? ""),
              width.isFinite, height.isFinite, width > 0, height > 0, width / height >= 0.2, width / height <= 5 else {
            throw ProbeError("PPTX页面比例无效。")
        }
        let ids = presentation.first("sldIdLst")?.children.filter { $0.name == "sldId" } ?? []
        guard (1...PPTXLimits.slides).contains(ids.count) else { throw ProbeError("支持1—\(PPTXLimits.slides)页的PPTX。") }
        var partCache: [String: Part] = [:]
        func part(_ name: String) throws -> Part {
            if let cached = partCache[name] { return cached }
            let loaded = Part(root: try xml(name), links: try relationships(name))
            partCache[name] = loaded
            return loaded
        }
        // Table styles (by id) and the deck's default one.
        var tableStyles: [String: XMLNode] = [:]
        var defaultTableStyle: String?
        if let link = links.values.first(where: { $0.kind == "tableStyles" && !$0.external }), let root = try? xml(link.target) {
            defaultTableStyle = root.attributes["def"]
            for style in root.children where style.name == "tblStyle" { if let id = style.attributes["styleId"] { tableStyles[id] = style } }
        }
        let fonts = embeddedFonts(presentation, links: links, bytes: bytes)
        let defaultTextStyle = presentation.child("defaultTextStyle")
        var slides: [ParsedSlide] = []
        for (index, id) in ids.enumerated() {
            let relationshipID = id.attributes.first { $0.key.hasSuffix(":id") }?.value ?? ""
            guard let link = links[relationshipID], link.kind == "slide", !link.external else {
                throw ProbeError("第\(index + 1)页关系无效。")
            }
            let slide = try xml(link.target)
            let slideLinks = try relationships(link.target)
            var notes = ""
            let noteLinks = slideLinks.values.filter { $0.kind == "notesSlide" }
            guard noteLinks.count <= 1, !noteLinks.contains(where: \.external) else {
                throw ProbeError("第\(index + 1)页备注关系无效。")
            }
            if let noteLink = noteLinks.first {
                notes = try extractNotes(xml(noteLink.target))
            }
            guard notes.count <= 40_000 else { throw ProbeError("第\(index + 1)页备注超过阶段0的40000字符限制。") }
            var warnings: [String] = []
            var elements: [SlideElement] = []
            var elementIDs: [Int] = []
            var owners: [[Int]] = []
            var styles: [Int: SlideShapeStyle] = [:]
            var charts: [Int: SlideChart] = [:]
            // The slide inherits from its layout, which inherits from its master; the master names the theme.
            let layoutName = slideLinks.values.first(where: { $0.kind == "slideLayout" && !$0.external })?.target
            let layout = layoutName.flatMap { try? part($0) }
            let masterName = layout?.links.values.first(where: { $0.kind == "slideMaster" && !$0.external })?.target
            let master = masterName.flatMap { try? part($0) }
            var palette = SlidePalette()
            if let themeName = master?.links.values.first(where: { $0.kind == "theme" && !$0.external })?.target,
               let theme = try? part(themeName).root { palette.load(theme: theme) }
            palette.remap(master?.root.child("clrMap"))
            palette.remap(layout?.root.child("clrMapOvr")?.child("overrideClrMapping"))
            palette.remap(slide.child("clrMapOvr")?.child("overrideClrMapping"))
            let slidePart = Part(root: slide, links: slideLinks)
            func shapes(_ p: Part?) -> [XMLNode] { p?.root.child("cSld")?.child("spTree")?.children ?? [] }
            let layoutShapes = shapes(layout), masterShapes = shapes(master)
            /// The layout and master placeholders a slide placeholder inherits position, text style and box settings from.
            func inheritedPlaceholders(_ node: XMLNode) -> [XMLNode] {
                guard let ph = node.child("nvSpPr")?.first("ph") ?? node.child("nvPicPr")?.first("ph") ?? node.first("ph") else { return [] }
                let type = ph.attributes["type"] ?? "body", idx = ph.attributes["idx"]
                func sameKind(_ otherType: String) -> Bool {
                    otherType == type || (["title", "ctrTitle"].contains(type) && ["title", "ctrTitle"].contains(otherType))
                        || (type == "subTitle" && otherType == "body") || (type == "obj" && otherType == "body")
                }
                func find(in list: [XMLNode], byIndex: Bool) -> XMLNode? {
                    let candidates = list.filter { $0.first("ph") != nil }
                    if byIndex, let idx, let hit = candidates.first(where: { $0.first("ph")?.attributes["idx"] == idx }) { return hit }
                    return candidates.first { sameKind($0.first("ph")?.attributes["type"] ?? "body") }
                }
                return [find(in: layoutShapes, byIndex: true), find(in: masterShapes, byIndex: false)].compactMap { $0 }
            }
            func placeholderFrame(_ node: XMLNode) -> SlideRect? {
                for candidate in inheritedPlaceholders(node) { if let f = frame(candidate) { return f } }
                // Last resort: the usual place of that kind of placeholder on the page.
                switch node.first("ph")?.attributes["type"] ?? "body" {
                case "title", "ctrTitle": return SlideRect(x: width * 0.06, y: height * 0.05, width: width * 0.88, height: height * 0.18)
                case "subTitle": return SlideRect(x: width * 0.12, y: height * 0.45, width: width * 0.76, height: height * 0.2)
                default: return SlideRect(x: width * 0.06, y: height * 0.26, width: width * 0.88, height: height * 0.66)
                }
            }
            let txStyles = master?.root.child("txStyles")
            var plainTexts: [String] = []
            func add(_ element: SlideElement, id: Int, owners chain: [Int], style: SlideShapeStyle?) {
                if let style { styles[elements.count] = style }
                elements.append(element); elementIDs.append(id); owners.append(chain)
            }

            /// Paragraphs of a text body. `lists` are the list styles it inherits from, nearest first; `defaults` (a table
            /// style's cell text) sit between the body's own list style and the rest.
            func paragraphs(_ body: XMLNode, lists: [XMLNode?], fontRefColour: String?, fontScale: Double,
                            defaults: SlideTextProps? = nil) -> [SlideParagraph] {
                var numbering: [Int: Int] = [:]
                var result: [SlideParagraph] = []
                for paragraph in body.children where paragraph.name == "p" {
                    let pPr = paragraph.child("pPr")
                    let level = min(9, max(1, (Int(pPr?.attributes["lvl"] ?? "0") ?? 0) + 1))
                    var base = SlideTextProps()
                    base.take(paragraph: pPr, palette: palette)
                    base.take(paragraph: lists.first??.child("lvl\(level)pPr"), palette: palette)
                    if let defaults {
                        if base.bold == nil { base.bold = defaults.bold }
                        if base.colour == nil { base.colour = defaults.colour }
                        if base.font == nil { base.font = defaults.font }
                    }
                    if base.colour == nil { base.colour = fontRefColour }
                    for list in lists.dropFirst() { base.take(paragraph: list?.child("lvl\(level)pPr"), palette: palette) }
                    let defaultColour = palette.scheme[palette.map["tx1"] ?? "dk1"] ?? "17212B"
                    let lineScale = 1 - (Double(body.child("bodyPr")?.child("normAutofit")?.attributes["lnSpcReduction"] ?? "") ?? 0) / 100000
                    var runs: [SlideRun] = []
                    for child in paragraph.children {
                        var props = SlideTextProps()
                        switch child.name {
                        case "r", "fld", "br": props.take(run: child.child("rPr"), palette: palette)
                        default: continue
                        }
                        let hyperlink = child.child("rPr")?.child("hlinkClick") != nil
                        if hyperlink, child.child("rPr")?.child("solidFill") == nil {
                            props.colour = palette.scheme[palette.map["hlink"] ?? "hlink"] ?? props.colour
                            props.underline = props.underline ?? true
                        }
                        props.size = props.size ?? base.size; props.bold = props.bold ?? base.bold; props.italic = props.italic ?? base.italic
                        props.colour = props.colour ?? base.colour; props.font = props.font ?? base.font
                        props.eastAsian = props.eastAsian ?? base.eastAsian
                        props.underline = props.underline ?? base.underline; props.strike = props.strike ?? base.strike
                        props.baseline = props.baseline ?? base.baseline; props.spacing = props.spacing ?? base.spacing
                        props.caps = props.caps ?? base.caps; props.highlight = props.highlight ?? base.highlight
                        if props.outline == nil { props.outline = base.outline; props.outlineWidth = base.outlineWidth }
                        if props.shadow == nil { props.shadow = base.shadow }
                        let points = min(400, max(1, (props.size ?? 18) * fontScale))
                        let text = child.name == "br" ? "\n" : child.paragraphText()
                        var run = SlideRun(text: text, points: points, fontName: props.font, bold: props.bold ?? false,
                                           italic: props.italic ?? false, color: props.colour ?? defaultColour)
                        run.eastAsianFont = props.eastAsian
                        run.underline = props.underline ?? false; run.strike = props.strike ?? false
                        run.baseline = props.baseline ?? 0; run.spacing = props.spacing ?? 0; run.caps = props.caps ?? false
                        run.highlight = props.highlight
                        if case .some(.some(let c)) = props.outline { run.outline = c; run.outlineWidth = props.outlineWidth ?? 12700 }
                        if case .some(.some(let s)) = props.shadow { run.shadow = s }
                        runs.append(run)
                    }
                    var item = SlideParagraph(runs: runs, alignment: base.align ?? "l")
                    if let spacing = base.lineSpacing {
                        if case .percent(let p) = spacing { item.lineSpacing = .percent(p * lineScale) } else { item.lineSpacing = spacing }
                    } else if lineScale < 1 { item.lineSpacing = .percent(lineScale) }
                    item.spaceBefore = base.spaceBefore; item.spaceAfter = base.spaceAfter
                    item.marginLeft = base.marginLeft ?? 0; item.indent = base.indent ?? 0
                    var endProps = SlideTextProps(); endProps.take(run: paragraph.child("endParaRPr"), palette: palette)
                    item.endPoints = min(400, max(1, (endProps.size ?? base.size ?? 18) * fontScale))
                    // Bullets and numbering (only on paragraphs that have text).
                    let hasText = !runs.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    let mark = base.bulletKind.flatMap { $0 }
                    // Numbering restarts after a paragraph of the same level that is not numbered.
                    if hasText, mark?.name != "buAutoNum" { numbering[level] = nil }
                    if let mark, hasText {
                        var text: String?
                        if mark.name == "buChar" {
                            text = bulletCharacter(mark.attributes["char"] ?? "•", font: base.bulletFont)
                        } else {
                            let start = Int(mark.attributes["startAt"] ?? "1") ?? 1
                            let n = (numbering[level] ?? (start - 1)) + 1
                            numbering[level] = n
                            text = numberLabel(n, scheme: mark.attributes["type"] ?? "arabicPeriod")
                        }
                        if let text {
                            item.bullet = SlideBullet(text: text, font: mark.name == "buChar" ? base.bulletFont.flatMap(symbolFontFallback) : nil,
                                                      color: base.bulletColour, size: base.bulletSize ?? 1)
                        }
                    }
                    for deeper in numbering.keys where deeper > level { numbering[deeper] = nil }
                    result.append(item)
                }
                return result
            }

            /// Draws one shape tree node. `decorative` nodes come from the layout or master (their placeholders are only
            /// templates and are skipped); `place` maps child coordinates of enclosing groups onto the page.
            func emit(_ node: XMLNode, owner: Part, place: GroupPlacement, decorative: Bool, chain: [Int], ownIDs: Bool = true) throws {
                switch node.name {
                case "nvGrpSpPr", "grpSpPr", "extLst", "contentPart": return
                case "AlternateContent":
                    // The fallback holds what older readers draw; use the newer choice only when there is none.
                    let fallback = node.child("Fallback")?.children ?? []
                    let chosen = fallback.isEmpty ? (node.child("Choice")?.children ?? []) : fallback
                    for child in chosen { try emit(child, owner: owner, place: place, decorative: decorative, chain: chain) }
                    return
                case "grpSp":
                    if node.child("nvGrpSpPr")?.child("cNvPr")?.attributes["hidden"] == "1" { return }
                    let inner = place.entering(node.child("grpSpPr")?.child("xfrm"))
                    let groupID = decorative ? nil : Int(node.child("nvGrpSpPr")?.child("cNvPr")?.attributes["id"] ?? "")
                    for child in node.children {
                        try emit(child, owner: owner, place: inner, decorative: decorative, chain: chain + (groupID.map { [$0] } ?? []))
                    }
                    return
                case "graphicFrame":
                    try emitFrame(node, owner: owner, place: place, decorative: decorative, chain: chain)
                    return
                case "sp", "pic", "cxnSp": break
                default:
                    if !decorative { warnings.append("不支持对象：\(node.name)") }
                    return
                }
                let nvPr = node.children.first { $0.name.hasPrefix("nv") }
                if nvPr?.child("cNvPr")?.attributes["hidden"] == "1" { return }
                let isPlaceholder = nvPr?.first("ph") != nil
                if decorative && isPlaceholder { return }
                let inherited = decorative ? [] : inheritedPlaceholders(node)
                guard let raw = frame(node) ?? (decorative ? nil : placeholderFrame(node)) else {
                    if !decorative { warnings.append("有对象没有位置信息，已跳过。") }
                    return
                }
                let placed = place.place(raw)
                let rect = placed.rect
                let shapeID = decorative || !ownIDs ? -1 : (Int(nvPr?.child("cNvPr")?.attributes["id"] ?? "") ?? -1)
                let transform = node.child("spPr")?.child("xfrm") ?? node.child("xfrm")
                let properties = node.child("spPr")
                var style = SlideShapeStyle()
                style.rotation = (Double(transform?.attributes["rot"] ?? "") ?? 0) / 60000 + placed.rotation
                style.flipH = (transform?.attributes["flipH"] == "1") != placed.flipH
                style.flipV = (transform?.attributes["flipV"] == "1") != placed.flipV
                // Geometry from the shape, else its placeholder.
                let spPrs = [properties] + inherited.map { $0.child("spPr") }
                if let custom = properties?.child("custGeom") {
                    style.paths = PPTXGeometry.paths(custom, width: raw.width, height: raw.height)
                    style.kind = style.paths.isEmpty ? "rect" : "custom"
                } else if let geometry = spPrs.lazy.compactMap({ $0?.child("prstGeom") }).first {
                    style.kind = geometry.attributes["prst"] ?? "rect"
                    for gd in geometry.child("avLst")?.children ?? [] {
                        guard let name = gd.attributes["name"], let value = (gd.attributes["fmla"] ?? "").split(separator: " ").last.flatMap({ Double($0) }) else { continue }
                        style.adjusts[name] = value
                    }
                    style.adjust = style.adjusts["adj"] ?? style.adjusts["adj1"]
                }
                let shapeStyle = node.child("style")
                // Fill: the shape's, else its placeholder's, else its theme style reference.
                var fill: SlidePalette.Fill = .unspecified
                for candidate in spPrs { if case .unspecified = fill { fill = palette.fill(candidate) } }
                if case .unspecified = fill, let ref = shapeStyle?.child("fillRef"), let idx = Int(ref.attributes["idx"] ?? "0"), idx > 0 {
                    fill = idx >= 1001 ? palette.themeFill(palette.backgroundStyles, index: idx - 1001, ref: ref)
                                       : palette.themeFill(palette.fillStyles, index: idx - 1, ref: ref)
                    if case .unspecified = fill, let c = palette.colour(in: ref) { fill = .colour(c) }
                }
                switch fill {
                case .colour(let c): style.fill = c
                case .gradient(let g): style.gradient = g; style.fill = g.stops[g.stops.count / 2].color
                case .picture(let blipFill):
                    if let id = blipFill.first("blip")?.attribute("embed"), let image = owner.links[id], !image.external {
                        style.imageFill = try? bytes(image.target)
                        style.crop = crop(blipFill.child("srcRect"))
                        style.imageAlpha = imageAlpha(blipFill)
                    }
                default: break
                }
                // Line.
                let lineNode = spPrs.lazy.compactMap { $0?.child("ln") }.first
                let lnRef = shapeStyle?.child("lnRef"), lnIdx = Int(lnRef?.attributes["idx"] ?? "0") ?? 0
                let themeLine: XMLNode? = lnIdx > 0 && palette.lineStyles.indices.contains(lnIdx - 1) ? palette.lineStyles[lnIdx - 1] : nil
                if let lineNode, lineNode.child("noFill") != nil {
                    style.line = nil
                } else {
                    style.line = palette.solid(lineNode) ?? lineNode?.child("gradFill").flatMap { palette.gradient($0)?.stops.first?.color }
                    if style.line == nil, lnIdx > 0 { style.line = palette.referencing(lnRef).solid(themeLine) ?? palette.colour(in: lnRef) }
                    style.lineWidth = Double(lineNode?.attributes["w"] ?? "") ?? Double(themeLine?.attributes["w"] ?? "") ?? 12700
                    style.dash = (lineNode?.child("prstDash") ?? themeLine?.child("prstDash"))?.attributes["val"].flatMap { $0 == "solid" ? nil : $0 }
                    style.headEnd = lineNode?.child("headEnd")?.attributes["type"].flatMap { $0 == "none" ? nil : $0 }
                    style.tailEnd = lineNode?.child("tailEnd")?.attributes["type"].flatMap { $0 == "none" ? nil : $0 }
                }
                // Shadow: the shape's effects, else the theme effect style it references.
                if let effects = properties?.child("effectLst") { style.shadow = palette.shadow(effects) }
                else if let ref = shapeStyle?.child("effectRef"), let idx = Int(ref.attributes["idx"] ?? "0"), idx > 0, palette.effectStyles.indices.contains(idx - 1) {
                    style.shadow = palette.referencing(ref).shadow(palette.effectStyles[idx - 1].child("effectLst"))
                }
                if ["line", "straightConnector1"].contains(style.kind) || (node.name == "cxnSp" && style.kind == "rect") { style.kind = "line" }
                if node.name == "cxnSp" || style.kind == "line" { style.fill = nil; style.gradient = nil; style.imageFill = nil }
                if node.name == "pic" {
                    guard let blipFill = node.child("blipFill"), let imageID = blipFill.first("blip")?.attribute("embed"),
                          let imageLink = owner.links[imageID], !imageLink.external else {
                        if !decorative { warnings.append("图片引用缺失或为外部图片；没有发起网络请求。") }
                        return
                    }
                    style.crop = crop(blipFill.child("srcRect"))
                    style.imageAlpha = imageAlpha(blipFill)
                    style.fill = nil; style.gradient = nil
                    add(.image(rect, try bytes(imageLink.target)), id: shapeID, owners: chain, style: style)
                    return
                }
                let body = node.child("txBody")
                let hasText = body.map { !$0.descendants("t").map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
                let painted = style.fill != nil || style.gradient != nil || style.line != nil || style.imageFill != nil
                guard let body, hasText else {
                    if painted {
                        add(.shape(rect, kind: style.kind, fill: style.fill ?? ""), id: shapeID, owners: chain, style: style)
                    }
                    return
                }
                // Text box: anchor, insets, wrapping and autofit from the shape's bodyPr, else its placeholder's.
                let bodies = [body.child("bodyPr")] + inherited.map { $0.child("txBody")?.child("bodyPr") }
                func bodyAttribute(_ name: String) -> String? { bodies.lazy.compactMap { $0?.attributes[name] }.first }
                style.anchor = bodyAttribute("anchor") ?? "t"
                style.insets = zip(["lIns", "tIns", "rIns", "bIns"], style.insets).map { Double(bodyAttribute($0) ?? "") ?? $1 }
                style.wrap = bodyAttribute("wrap") != "none"
                style.vertical = bodyAttribute("vert").flatMap { $0 == "horz" ? nil : $0 }
                if let fit = bodies.lazy.compactMap({ $0?.children.first { ["normAutofit", "spAutoFit", "noAutofit"].contains($0.name) } }).first {
                    style.autofit = fit.name == "normAutofit" ? "norm" : fit.name == "spAutoFit" ? "shape" : nil
                }
                let autofit = body.child("bodyPr")?.child("normAutofit")
                let fontScale = (Double(autofit?.attributes["fontScale"] ?? "") ?? 100000) / 100000
                // Where run formatting comes from, nearest first.
                let type = node.first("ph")?.attributes["type"] ?? "body"
                let masterStyle = !isPlaceholder ? txStyles?.child("otherStyle")
                    : ["title", "ctrTitle"].contains(type) ? txStyles?.child("titleStyle")
                    : ["body", "subTitle", "obj", "tx"].contains(type) || node.first("ph")?.attributes["type"] == nil ? txStyles?.child("bodyStyle")
                    : txStyles?.child("otherStyle")
                let lists = [body.child("lstStyle")] + inherited.map { $0.child("txBody")?.child("lstStyle") } + [masterStyle, isPlaceholder ? nil : defaultTextStyle]
                let fontRef = shapeStyle?.child("fontRef")
                let fontRefColour = palette.colour(in: fontRef)
                var fontDefaults: SlideTextProps?
                if let face = fontRef?.attributes["idx"], fontRef != nil {
                    var d = SlideTextProps(); d.font = face == "major" ? palette.majorFont : palette.minorFont
                    d.colour = fontRefColour; fontDefaults = d
                }
                let list = paragraphs(body, lists: lists, fontRefColour: fontRefColour, fontScale: fontScale, defaults: fontDefaults)
                if !decorative { plainTexts.append(body.descendants("p").map { $0.paragraphText() }.joined(separator: "\n")) }
                add(.text(rect, list, fill: style.fill), id: shapeID, owners: chain, style: style)
            }

            /// A graphic frame: a table, chart, SmartArt diagram or embedded object.
            func emitFrame(_ node: XMLNode, owner: Part, place: GroupPlacement, decorative: Bool, chain: [Int]) throws {
                if node.child("nvGraphicFramePr")?.child("cNvPr")?.attributes["hidden"] == "1" { return }
                guard let raw = frame(node) else { if !decorative { warnings.append("有对象没有位置信息，已跳过。") }; return }
                let placed = place.place(raw)
                let frameID = decorative ? -1 : (Int(node.child("nvGraphicFramePr")?.child("cNvPr")?.attributes["id"] ?? "") ?? -1)
                let inner = chain + (frameID >= 0 ? [frameID] : [])
                guard let data = node.first("graphicData") else { return }
                let uri = data.attributes["uri"] ?? ""
                if let table = data.child("tbl") {
                    emitTable(table, rect: placed.rect, chain: inner)
                } else if uri.hasSuffix("/chart") || data.first("chart") != nil {
                    guard let id = data.first("chart")?.attribute("id"), let link = owner.links[id], !link.external,
                          let root = try? xml(link.target), let chart = PPTXChart.read(root, palette: palette) else {
                        if !decorative { warnings.append("有图表无法读取，已跳过。") }
                        return
                    }
                    charts[elements.count] = chart
                    add(.shape(placed.rect, kind: "chart", fill: ""), id: frameID, owners: chain, style: nil)
                    if !decorative { plainTexts.append(([chart.title ?? ""] + chart.categories).joined(separator: " ")) }
                } else if uri.hasSuffix("/diagram") || data.first("relIds") != nil {
                    // SmartArt: PowerPoint saves the laid-out shapes in a drawing part; draw those.
                    var drawing: Relationship?
                    if let dm = data.first("relIds")?.attribute("dm"), let dataLink = owner.links[dm], !dataLink.external,
                       let dataRoot = try? xml(dataLink.target), let relId = dataRoot.first("dataModelExt")?.attributes["relId"] {
                        drawing = owner.links[relId]
                    }
                    if drawing == nil {
                        let drawings = owner.links.values.filter { $0.kind == "diagramDrawing" && !$0.external }
                        if drawings.count == 1 { drawing = drawings[0] }
                    }
                    guard let drawing, let drawingPart = try? part(drawing.target) else {
                        if !decorative { warnings.append("SmartArt 没有保存排好的图形，已跳过。") }
                        return
                    }
                    let space = place.translated(by: raw)
                    for child in drawingPart.root.first("spTree")?.children ?? [] {
                        try emitDiagramShape(child, owner: drawingPart, place: space, chain: inner)
                    }
                } else if let picture = data.first("pic") {
                    // An embedded object (Excel sheet, equation…) shows the picture saved with it.
                    var copy = picture
                    if frame(picture) == nil {
                        copy = XMLNode(name: "pic", attributes: [:])
                        copy.children = picture.children.filter { $0.name != "spPr" }
                        let spPr = XMLNode(name: "spPr", attributes: [:])
                        spPr.children = [node.child("xfrm")].compactMap { $0 }
                        copy.children.append(spPr)
                    }
                    try emit(copy, owner: owner, place: place, decorative: decorative, chain: chain)
                } else if !decorative {
                    warnings.append("不支持的嵌入对象，已跳过。")
                }
            }

            /// A SmartArt drawing shape: like a slide shape, but its text may sit in its own box (`txXfrm`).
            func emitDiagramShape(_ node: XMLNode, owner: Part, place: GroupPlacement, chain: [Int]) throws {
                if node.name == "grpSp" {
                    let inner = place.entering(node.child("grpSpPr")?.child("xfrm"))
                    for child in node.children { try emitDiagramShape(child, owner: owner, place: inner, chain: chain) }
                    return
                }
                guard node.name == "sp" else { return }
                if let textFrame = node.child("txXfrm"), let body = node.child("txBody") {
                    // Shape without its text, then the text in its own box.
                    let shape = XMLNode(name: "sp", attributes: [:]); shape.children = node.children.filter { $0.name != "txBody" && $0.name != "txXfrm" }
                    try emit(shape, owner: owner, place: place, decorative: false, chain: chain, ownIDs: false)
                    let text = XMLNode(name: "sp", attributes: [:])
                    let box = XMLNode(name: "xfrm", attributes: textFrame.attributes); box.children = textFrame.children
                    let spPr = XMLNode(name: "spPr", attributes: [:]); spPr.children = [box]
                    let noFill = XMLNode(name: "noFill", attributes: [:]); spPr.children.append(noFill)
                    let ln = XMLNode(name: "ln", attributes: [:]); ln.children = [XMLNode(name: "noFill", attributes: [:])]; spPr.children.append(ln)
                    text.children = [spPr, body] + node.children.filter { $0.name == "style" }
                    try emit(text, owner: owner, place: place, decorative: false, chain: chain, ownIDs: false)
                } else {
                    try emit(node, owner: owner, place: place, decorative: false, chain: chain, ownIDs: false)
                }
            }

            /// A table: each cell becomes a box (fill, text) and the grid lines are drawn over them.
            func emitTable(_ table: XMLNode, rect: SlideRect, chain: [Int]) {
                let columns = (table.child("tblGrid")?.children ?? []).filter { $0.name == "gridCol" }.map { Double($0.attributes["w"] ?? "0") ?? 0 }
                let rows = table.children.filter { $0.name == "tr" }
                guard !columns.isEmpty, !rows.isEmpty else { return }
                let heights = rows.map { Double($0.attributes["h"] ?? "0") ?? 0 }
                let tblPr = table.child("tblPr")
                func flag(_ name: String) -> Bool { ["1", "true"].contains(tblPr?.attributes[name] ?? "") }
                let styleID = tblPr?.child("tableStyleId")?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? defaultTableStyle
                let tableStyle = styleID.flatMap { tableStyles[$0] } ?? (styleID == nil ? nil : builtInTableStyle(styleID!))
                // Scale the grid to the frame (PowerPoint saves both; they match unless the frame was stretched).
                let totalW = columns.reduce(0, +), totalH = heights.reduce(0, +)
                let sx = totalW > 0 ? rect.width / totalW : 1
                let sy = totalH > 0 ? rect.height / totalH : 1
                var xs = [rect.x]; for w in columns { xs.append(xs.last! + w * sx) }
                var ys = [rect.y]; for h in heights { ys.append(ys.last! + h * sy) }
                let tableFill = palette.fill(tblPr)
                struct Edge { var colour: String; var width: Double; var dash: String? }
                var horizontal: [[Edge?]] = Array(repeating: Array(repeating: nil, count: columns.count), count: rows.count + 1)
                var vertical: [[Edge?]] = Array(repeating: Array(repeating: nil, count: columns.count + 1), count: rows.count)
                func edge(_ ln: XMLNode?) -> Edge?? {
                    guard let ln else { return nil }
                    if ln.child("noFill") != nil { return .some(nil) }
                    guard let c = palette.solid(ln) else { return nil }
                    return .some(Edge(colour: c, width: Double(ln.attributes["w"] ?? "") ?? 12700,
                                      dash: ln.child("prstDash")?.attributes["val"].flatMap { $0 == "solid" ? nil : $0 }))
                }
                /// Table-style parts that apply to a cell, weakest first.
                func parts(row: Int, column: Int) -> [XMLNode] {
                    guard let tableStyle else { return [] }
                    var names = ["wholeTbl"]
                    let firstRow = flag("firstRow"), lastRow = flag("lastRow"), firstCol = flag("firstCol"), lastCol = flag("lastCol")
                    let bodyRow = row - (firstRow ? 1 : 0)
                    if flag("bandCol") { names.append((column - (firstCol ? 1 : 0)) % 2 == 0 ? "band1V" : "band2V") }
                    if flag("bandRow"), !(firstRow && row == 0), !(lastRow && row == rows.count - 1) { names.append(bodyRow % 2 == 0 ? "band1H" : "band2H") }
                    if firstCol && column == 0 { names.append("firstCol") }
                    if lastCol && column == columns.count - 1 { names.append("lastCol") }
                    if lastRow && row == rows.count - 1 { names.append("lastRow") }
                    if firstRow && row == 0 { names.append("firstRow") }
                    return names.compactMap { tableStyle.child($0) }
                }
                var occupied = Set<[Int]>()
                for (r, row) in rows.enumerated() {
                    var c = 0
                    for cell in row.children where cell.name == "tc" {
                        defer { c += 1 }
                        guard c < columns.count else { break }
                        if cell.attributes["hMerge"] == "1" || cell.attributes["vMerge"] == "1" || occupied.contains([r, c]) { continue }
                        let spanC = max(1, min(columns.count - c, Int(cell.attributes["gridSpan"] ?? "1") ?? 1))
                        let spanR = max(1, min(rows.count - r, Int(cell.attributes["rowSpan"] ?? "1") ?? 1))
                        for rr in r..<(r + spanR) { for cc in c..<(c + spanC) { occupied.insert([rr, cc]) } }
                        let box = SlideRect(x: xs[c], y: ys[r], width: xs[c + spanC] - xs[c], height: ys[r + spanR] - ys[r])
                        let tcPr = cell.child("tcPr")
                        let styleParts = parts(row: r, column: c)
                        var style = SlideShapeStyle(); style.tableCell = true
                        // Fill: the cell's own, else the strongest table-style part with one, else the table's.
                        var fill = palette.fill(tcPr)
                        if case .unspecified = fill {
                            for part in styleParts.reversed() {
                                guard let tcStyle = part.child("tcStyle") else { continue }
                                let f = palette.fill(tcStyle.child("fill"))
                                if case .unspecified = f {
                                    if let ref = tcStyle.child("fillRef"), let c = palette.colour(in: ref) { fill = .colour(c); break }
                                    continue
                                }
                                fill = f; break
                            }
                        }
                        if case .unspecified = fill { fill = tableFill }
                        switch fill {
                        case .colour(let c): style.fill = c
                        case .gradient(let g): style.gradient = g; style.fill = g.stops[g.stops.count / 2].color
                        default: break
                        }
                        style.anchor = tcPr?.attributes["anchor"] ?? "t"
                        style.insets = [Double(tcPr?.attributes["marL"] ?? "") ?? 91440, Double(tcPr?.attributes["marT"] ?? "") ?? 45720,
                                        Double(tcPr?.attributes["marR"] ?? "") ?? 91440, Double(tcPr?.attributes["marB"] ?? "") ?? 45720]
                        if let vert = tcPr?.attributes["vert"], vert != "horz" { style.vertical = vert }
                        // Text defaults from the table style (bold, colour).
                        var defaults = SlideTextProps()
                        for part in styleParts.reversed() {
                            guard let tx = part.child("tcTxStyle") else { continue }
                            if defaults.bold == nil, let b = tx.attributes["b"] { defaults.bold = b == "on" }
                            if defaults.colour == nil { defaults.colour = palette.colour(in: tx) ?? palette.colour(in: tx.child("fontRef")) }
                        }
                        // Borders: style parts first, then the cell's own lines win.
                        func setEdges(_ get: (String) -> XMLNode?) {
                            let lastRowIndex = r + spanR, lastColIndex = c + spanC
                            if case .some(let e) = edge(get("top")) { for cc in c..<lastColIndex { horizontal[r][cc] = e } }
                            if case .some(let e) = edge(get("bottom")) { for cc in c..<lastColIndex { horizontal[lastRowIndex][cc] = e } }
                            if case .some(let e) = edge(get("left")) { for rr in r..<lastRowIndex { vertical[rr][c] = e } }
                            if case .some(let e) = edge(get("right")) { for rr in r..<lastRowIndex { vertical[rr][lastColIndex] = e } }
                        }
                        for part in styleParts {
                            guard let borders = part.child("tcStyle")?.child("tcBdr") else { continue }
                            func ln(_ side: String) -> XMLNode? {
                                guard let b = borders.child(side) else { return nil }
                                if let l = b.child("ln") { return l }
                                if let ref = b.child("lnRef"), let colour = palette.colour(in: ref) {
                                    let l = XMLNode(name: "ln", attributes: ["w": "12700"])
                                    let solid = XMLNode(name: "solidFill", attributes: [:])
                                    solid.children = [XMLNode(name: "srgbClr", attributes: ["val": String(colour.prefix(6))])]
                                    l.children = [solid]; return l
                                }
                                return nil
                            }
                            // Inside lines of the table style apply between cells, outer ones at the edge.
                            setEdges { side in
                                switch side {
                                case "top": return r == 0 ? ln("top") : ln("insideH") ?? ln("top")
                                case "bottom": return r + spanR == rows.count ? ln("bottom") : ln("insideH") ?? ln("bottom")
                                case "left": return c == 0 ? ln("left") : ln("insideV") ?? ln("left")
                                default: return c + spanC == columns.count ? ln("right") : ln("insideV") ?? ln("right")
                                }
                            }
                        }
                        setEdges { side in tcPr?.child(["top": "lnT", "bottom": "lnB", "left": "lnL", "right": "lnR"][side]!) }
                        let lists: [XMLNode?] = [cell.child("txBody")?.child("lstStyle"), txStyles?.child("otherStyle"), defaultTextStyle]
                        if let body = cell.child("txBody"), !body.descendants("t").map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            let list = paragraphs(body, lists: lists, fontRefColour: nil, fontScale: 1, defaults: defaults)
                            plainTexts.append(body.descendants("p").map { $0.paragraphText() }.joined(separator: "\n"))
                            add(.text(box, list, fill: style.fill), id: -1, owners: chain, style: style)
                        } else if style.fill != nil || style.gradient != nil {
                            add(.shape(box, kind: "rect", fill: style.fill ?? ""), id: -1, owners: chain, style: style)
                        }
                    }
                }
                // Grid lines over the cells.
                func line(_ from: (Double, Double), _ to: (Double, Double), _ e: Edge) {
                    var style = SlideShapeStyle(); style.kind = "line"; style.line = e.colour; style.lineWidth = e.width; style.dash = e.dash
                    add(.shape(SlideRect(x: from.0, y: from.1, width: to.0 - from.0, height: to.1 - from.1), kind: "line", fill: ""), id: -1, owners: chain, style: style)
                }
                for r in 0...rows.count { for c in 0..<columns.count { if let e = horizontal[r][c] { line((xs[c], ys[r]), (xs[c + 1], ys[r]), e) } } }
                for r in 0..<rows.count { for c in 0...columns.count { if let e = vertical[r][c] { line((xs[c], ys[r]), (xs[c], ys[r + 1]), e) } } }
            }

            // Template artwork first: the master's (unless the layout or slide hides it), then the layout's.
            let showMaster = slide.attributes["showMasterSp"] != "0" && layout?.root.attributes["showMasterSp"] != "0"
            if showMaster, let master { for node in masterShapes { try emit(node, owner: master, place: GroupPlacement(), decorative: true, chain: []) } }
            if slide.attributes["showMasterSp"] != "0", let layout { for node in layoutShapes { try emit(node, owner: layout, place: GroupPlacement(), decorative: true, chain: []) } }
            for node in slide.child("cSld")?.child("spTree")?.children ?? [] { try emit(node, owner: slidePart, place: GroupPlacement(), decorative: false, chain: []) }
            var build = PPTXAnimations.build(slide, warnings: &warnings)
            // Effects on objects that are not drawn (unsupported objects) have nothing to move. Groups, tables and
            // diagrams count through the elements they hold.
            let known = Set(elementIDs).union(owners.flatMap { $0 })
            let dropped = build.all.filter { !known.contains($0.target.shapeID) }.count
            if dropped > 0 {
                warnings.append("有\(dropped)个动画作用在不支持的对象上，已跳过。")
                build.entry.removeAll { !known.contains($0.target.shapeID) }
                build.clicks = build.clicks.map { $0.filter { known.contains($0.target.shapeID) } }.filter { !$0.isEmpty }
            }
            // Background: the slide's, else its layout's, else its master's.
            var background = "FFFFFF", backgroundImage: Data?, backgroundGradient: SlideGradient?
            for owner in [slidePart, layout, master].compactMap({ $0 }) {
                guard let bg = owner.root.child("cSld")?.child("bg") else { continue }
                var fill: SlidePalette.Fill = .unspecified
                if let properties = bg.child("bgPr") { fill = palette.fill(properties) }
                else if let ref = bg.child("bgRef"), let idx = Int(ref.attributes["idx"] ?? "0") {
                    fill = idx >= 1001 ? palette.themeFill(palette.backgroundStyles, index: idx - 1001, ref: ref)
                                       : palette.themeFill(palette.fillStyles, index: idx - 1, ref: ref)
                    if case .unspecified = fill, let c = palette.colour(in: ref) { fill = .colour(c) }
                }
                switch fill {
                case .colour(let c): background = String(c.prefix(6))
                case .gradient(let g): backgroundGradient = g; background = String(g.stops[0].color.prefix(6))
                case .picture(let blipFill):
                    if let id = blipFill.first("blip")?.attribute("embed"), let link = owner.links[id], !link.external {
                        backgroundImage = try? bytes(link.target)
                    }
                default: break
                }
                break
            }
            // A page made only of unsupported objects still keeps its place (and its notes) as a plain page.
            if elements.isEmpty && backgroundImage == nil { warnings.append("第\(index + 1)页没有可显示的对象，显示为空白页。") }
            var parsed = ParsedSlide(partName: link.target, width: width, height: height, background: background,
                                     elements: elements, notes: notes, warnings: warnings,
                                     plainText: plainTexts.joined(separator: "\n"),
                                     elementIDs: elementIDs, build: build, transition: PPTXAnimations.transition(slide))
            parsed.styles = styles; parsed.backgroundImage = backgroundImage; parsed.backgroundGradient = backgroundGradient
            parsed.owners = owners; parsed.charts = charts
            slides.append(parsed)
            progress?(slides.count, ids.count)
        }
        return ParsedDeck(slides: slides, fonts: fonts)
    }

    // MARK: - Helpers

    private static func crop(_ srcRect: XMLNode?) -> SlideCrop {
        func v(_ k: String) -> Double { (Double(srcRect?.attributes[k] ?? "") ?? 0) / 100000 }
        return SlideCrop(left: v("l"), top: v("t"), right: v("r"), bottom: v("b"))
    }
    private static func imageAlpha(_ blipFill: XMLNode) -> Double {
        guard let amount = blipFill.first("alphaModFix")?.attributes["amt"].flatMap(Double.init) else { return 1 }
        return max(0, min(1, amount / 100000))
    }

    /// Fonts saved in the deck. Embedded fonts are EOT containers: plain (or XOR-obscured) font data is unwrapped;
    /// MicroType-compressed ones are skipped (they fall back to a similar system font).
    private static func embeddedFonts(_ presentation: XMLNode, links: [String: Relationship], bytes: (String) throws -> Data) -> [SlideEmbeddedFont] {
        var result: [SlideEmbeddedFont] = []
        for font in presentation.first("embeddedFontLst")?.children ?? [] where font.name == "embeddedFont" {
            guard let typeface = font.child("font")?.attributes["typeface"], !typeface.isEmpty else { continue }
            for (kind, bold, italic) in [("regular", false, false), ("bold", true, false), ("italic", false, true), ("boldItalic", true, true)] {
                guard let id = font.child(kind)?.attribute("id"), let link = links[id], !link.external,
                      let data = try? bytes(link.target), let unwrapped = unwrapEOT(data) else { continue }
                result.append(SlideEmbeddedFont(typeface: typeface, bold: bold, italic: italic, data: unwrapped))
            }
        }
        return result
    }
    static func unwrapEOT(_ data: Data) -> Data? {
        let b = [UInt8](data)
        guard b.count > 82 else { return nil }
        func u32(_ o: Int) -> Int { Int(b[o]) | Int(b[o + 1]) << 8 | Int(b[o + 2]) << 16 | Int(b[o + 3]) << 24 }
        // Already a TrueType / OpenType file.
        let magic = Array(b[0..<4])
        if magic == [0, 1, 0, 0] || magic == Array("OTTO".utf8) || magic == Array("true".utf8) { return data }
        guard b[34] == 0x4C, b[35] == 0x50 else { return nil } // "LP"
        let eotSize = u32(0), fontSize = u32(4), flags = u32(12)
        guard flags & 0x4 == 0, fontSize > 0, eotSize <= b.count, fontSize <= eotSize else { return nil }
        var font = Array(b[(eotSize - fontSize)..<eotSize])
        if flags & 0x1000_0000 != 0 { font = font.map { $0 ^ 0x50 } }
        guard font.count > 4, [[0, 1, 0, 0], Array("OTTO".utf8), Array("true".utf8)].contains(Array(font[0..<4])) else { return nil }
        return Data(font)
    }

    /// Bullet characters in symbol fonts (Wingdings, Symbol) mapped to the Unicode marks they look like.
    public static func bulletCharacter(_ raw: String, font: String?) -> String {
        guard let scalar = raw.unicodeScalars.first else { return "•" }
        var code = scalar.value
        if code >= 0xF000 && code <= 0xF0FF { code -= 0xF000 }
        let face = (font ?? "").lowercased()
        if face.hasPrefix("wingdings") {
            let map: [UInt32: String] = [0x6C: "●", 0x6E: "■", 0x6F: "□", 0x70: "◻", 0x71: "❑", 0x72: "❒", 0x73: "◆", 0x74: "◆",
                                         0x75: "◆", 0x76: "❖", 0x77: "◆", 0xA7: "▪", 0xA8: "◻", 0x9F: "•", 0xA1: "○", 0xD8: "➢",
                                         0xE8: "➔", 0xE0: "→", 0xF0: "⇨", 0xFC: "✔", 0xFB: "✘", 0xFE: "☑", 0xFD: "☒", 0x4A: "☺",
                                         0x4C: "☹", 0x81: "①", 0xAB: "★", 0xB2: "✧", 0x7C: "❘", 0x3F: "✍", 0x2A: "✉", 0x26: "📖",
                                         0x41: "✌", 0x43: "👍", 0x46: "☞", 0x8C: "①"]
            return map[code] ?? "•"
        }
        if face == "symbol" {
            let map: [UInt32: String] = [0xB7: "•", 0x2D: "–", 0xA8: "♣", 0xA9: "♦", 0xAA: "♥", 0xAB: "♠", 0xAE: "→", 0xDE: "⇒", 0xD6: "√", 0x2A: "∗"]
            return map[code] ?? String(UnicodeScalar(code).map(Character.init) ?? "•")
        }
        if face.hasPrefix("monotype sorts") || face.hasPrefix("zapf") { return "▪" }
        return raw
    }
    /// Symbol fonts have no Unicode cmap we can rely on: draw the mapped mark in the paragraph's font.
    private static func symbolFontFallback(_ font: String) -> String? {
        let face = font.lowercased()
        return face.hasPrefix("wingdings") || face == "symbol" || face.hasPrefix("monotype sorts") || face.hasPrefix("zapf") ? nil : font
    }
    /// The label of number `n` in a DrawingML auto-numbering scheme (`arabicPeriod`, `alphaLcParenR`, `romanUcPeriod`…).
    static func numberLabel(_ n: Int, scheme: String) -> String {
        func roman(_ value: Int) -> String {
            let table: [(Int, String)] = [(1000, "m"), (900, "cm"), (500, "d"), (400, "cd"), (100, "c"), (90, "xc"), (50, "l"), (40, "xl"), (10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")]
            var v = max(1, value), s = ""
            for (k, t) in table { while v >= k { s += t; v -= k } }
            return s
        }
        func alpha(_ value: Int) -> String {
            var v = max(1, value), s = ""
            while v > 0 { v -= 1; s = String(UnicodeScalar(UInt8(97 + v % 26))) + s; v /= 26 }
            return s
        }
        func chinese(_ value: Int) -> String {
            let digits = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
            if value < 10 { return digits[max(0, value)] }
            if value < 20 { return "十" + (value % 10 == 0 ? "" : digits[value % 10]) }
            if value < 100 { return digits[value / 10] + "十" + (value % 10 == 0 ? "" : digits[value % 10]) }
            return String(value)
        }
        let core: String
        if scheme.hasPrefix("alphaLc") { core = alpha(n) }
        else if scheme.hasPrefix("alphaUc") { core = alpha(n).uppercased() }
        else if scheme.hasPrefix("romanLc") { core = roman(n) }
        else if scheme.hasPrefix("romanUc") { core = roman(n).uppercased() }
        else if scheme.hasPrefix("circleNum") { core = n >= 1 && n <= 20 ? String(UnicodeScalar(0x2460 + UInt32(n - 1))!) : String(n) }
        else if scheme.hasPrefix("ea1Chs") || scheme.hasPrefix("ea1Cht") || scheme.hasPrefix("ea1Jpn") { core = chinese(n) }
        else if scheme.hasPrefix("arabicDb") { core = String(n).map { String(UnicodeScalar(0xFF10 + UInt32(String($0))!)!) }.joined() }
        else { core = String(n) }
        if scheme.hasPrefix("circleNum") { return core }
        if scheme.hasSuffix("ParenBoth") { return "(" + core + ")" }
        if scheme.hasSuffix("ParenR") { return core + ")" }
        if scheme.hasSuffix("Plain") { return core }
        if scheme.hasPrefix("ea1Chs") || scheme.hasPrefix("ea1Cht") { return core + "、" }
        if scheme.hasPrefix("arabicDb") { return core + "．" }
        return core + "."
    }

    /// PowerPoint's built-in table styles that decks often name without saving: the default (Medium Style 2) in
    /// each accent; others fall back to the same look in accent 1.
    private static func builtInTableStyle(_ id: String) -> XMLNode? {
        let accents = ["{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}": "accent1", "{21E4AEA4-8DFA-4A89-87EB-49C32662AFE8}": "accent2",
                       "{F5AB1C69-6EDB-4FF4-983F-18BD219EF322}": "accent3", "{00A15C55-8517-42AA-B614-E9B94910E393}": "accent4",
                       "{7DF18680-E054-41AD-8BC1-D1AEF772440D}": "accent5", "{93296810-A885-4BE3-A3E7-6D5BEEA58F35}": "accent6",
                       "{073A0DAA-6AF3-43AB-8588-CEC1D06C72B9}": "dk1"]
        let accent = accents[id] ?? "accent1"
        func colour(_ tint: Int?) -> String {
            tint.map { "<a:schemeClr val=\"\(accent)\"><a:tint val=\"\($0)\"/></a:schemeClr>" } ?? "<a:schemeClr val=\"\(accent)\"/>"
        }
        let border = "<a:ln w=\"12700\"><a:solidFill><a:schemeClr val=\"lt1\"/></a:solidFill></a:ln>"
        let xml = """
        <a:tblStyle xmlns:a="urn:a" styleId="\(id)">
        <a:wholeTbl><a:tcTxStyle><a:schemeClr val="dk1"/></a:tcTxStyle><a:tcStyle><a:tcBdr>
        <a:left>\(border)</a:left><a:right>\(border)</a:right><a:top>\(border)</a:top><a:bottom>\(border)</a:bottom>
        <a:insideH>\(border)</a:insideH><a:insideV>\(border)</a:insideV></a:tcBdr>
        <a:fill><a:solidFill>\(colour(20000))</a:solidFill></a:fill></a:tcStyle></a:wholeTbl>
        <a:band1H><a:tcStyle><a:fill><a:solidFill>\(colour(40000))</a:solidFill></a:fill></a:tcStyle></a:band1H>
        <a:band1V><a:tcStyle><a:fill><a:solidFill>\(colour(40000))</a:solidFill></a:fill></a:tcStyle></a:band1V>
        <a:lastCol><a:tcTxStyle b="on"><a:schemeClr val="lt1"/></a:tcTxStyle><a:tcStyle><a:fill><a:solidFill>\(colour(nil))</a:solidFill></a:fill></a:tcStyle></a:lastCol>
        <a:firstCol><a:tcTxStyle b="on"><a:schemeClr val="lt1"/></a:tcTxStyle><a:tcStyle><a:fill><a:solidFill>\(colour(nil))</a:solidFill></a:fill></a:tcStyle></a:firstCol>
        <a:lastRow><a:tcTxStyle b="on"><a:schemeClr val="lt1"/></a:tcTxStyle><a:tcStyle><a:fill><a:solidFill>\(colour(nil))</a:solidFill></a:fill></a:tcStyle></a:lastRow>
        <a:firstRow><a:tcTxStyle b="on"><a:schemeClr val="lt1"/></a:tcTxStyle><a:tcStyle><a:fill><a:solidFill>\(colour(nil))</a:solidFill></a:fill></a:tcStyle></a:firstRow>
        </a:tblStyle>
        """
        return try? XMLTree.read(Data(xml.utf8), part: "tableStyle")
    }

    static func resolve(owner: String, target: String) throws -> String {
        let decoded = target.removingPercentEncoding ?? target
        guard !decoded.contains("\\"), !decoded.isEmpty else { throw ProbeError("部件路径无效。") }
        var parts = decoded.hasPrefix("/") ? [] : Array(owner.split(separator: "/").dropLast()).map(String.init)
        for part in decoded.split(separator: "/").map(String.init) {
            if part == "." { continue }
            if part == ".." {
                guard !parts.isEmpty else { throw ProbeError("部件路径越过PPTX包根目录。") }
                parts.removeLast()
            } else { parts.append(part) }
        }
        return parts.joined(separator: "/")
    }

    static func extractNotes(_ root: XMLNode) -> String {
        root.descendants("sp").compactMap { shape -> String? in
            let placeholders = shape.descendants("ph")
            if !placeholders.isEmpty && !placeholders.contains(where: { $0.attributes["type"] == "body" }) { return nil }
            let text = shape.descendants("p").map { $0.formattedParagraphText() }.joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }.joined(separator: "\n\n")
    }

    private static func frame(_ node: XMLNode) -> SlideRect? {
        let own = node.child("spPr")?.child("xfrm") ?? node.child("grpSpPr")?.child("xfrm") ?? node.child("xfrm")
        guard let transform = own ?? node.first("xfrm"), let offset = transform.first("off"),
              let size = transform.first("ext"),
              let x = Double(offset.attributes["x"] ?? ""), let y = Double(offset.attributes["y"] ?? ""),
              let width = Double(size.attributes["cx"] ?? ""), let height = Double(size.attributes["cy"] ?? ""),
              [x, y, width, height].allSatisfy(\.isFinite), width >= 0, height >= 0, width + height > 0 else { return nil }
        return SlideRect(x: x, y: y, width: width, height: height)
    }
}
