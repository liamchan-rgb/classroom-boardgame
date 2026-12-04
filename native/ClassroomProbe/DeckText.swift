import UIKit
import CoreText
import ClassroomProbeCore

// MARK: - Fonts

/// Finds a font for a typeface a deck names: the font itself when the device has it (including fonts embedded in
/// the deck), else the closest Apple font (Office's Chinese fonts map to PingFang / Songti / Kaiti…, Calibri to
/// Helvetica Neue…). Apple's downloadable Chinese fonts are fetched in the background the first time a deck uses them.
enum DeckFonts {
    private static let lock = NSLock()
    private static var resolved: [String: String] = [:]
    private static var missing: Set<String> = []
    private static var requested: Set<String> = []
    private static var registered: Set<String> = []

    /// Families tried for a requested typeface (lower-cased key), best first.
    private static let aliases: [String: [String]] = {
        var map: [String: [String]] = [:]
        func add(_ names: [String], _ families: [String]) { for n in names { map[n.lowercased()] = families } }
        add(["Microsoft YaHei", "微软雅黑", "Microsoft YaHei UI", "Microsoft YaHei Light", "微软雅黑 Light", "等线", "DengXian", "等线 Light", "DengXian Light",
             "黑体", "SimHei", "思源黑体", "Source Han Sans", "Source Han Sans SC", "Source Han Sans CN", "Noto Sans SC", "Noto Sans CJK SC", "Noto Sans S Chinese",
             "苹方", "PingFang", "华文黑体", "STHeiti", "华文细黑", "STXihei", "方正兰亭黑", "方正兰亭黑简体", "方正黑体", "方正黑体简体", "FZHei-B01S",
             "Microsoft JhengHei", "微軟正黑體", "MS Gothic", "Meiryo", "Yu Gothic", "Malgun Gothic", "阿里巴巴普惠体", "HarmonyOS Sans SC", "OPPOSans",
             "站酷高端黑", "优设标题黑", "庞门正道标题体", "锐字真言体", "思源黑体 CN", "思源黑体 CN Bold", "思源黑体 CN Medium", "思源黑体 Heavy"],
            ["PingFang SC", "Heiti SC", "Helvetica Neue"])
        add(["宋体", "SimSun", "新宋体", "NSimSun", "华文宋体", "STSong", "华文中宋", "STZhongsong", "方正书宋", "方正书宋简体", "思源宋体", "Source Han Serif",
             "Source Han Serif SC", "Noto Serif SC", "Noto Serif CJK SC", "宋体-简", "MingLiU", "PMingLiU", "新細明體", "MS Mincho", "Yu Mincho", "方正小标宋", "方正小标宋简体"],
            ["Songti SC", "STSong", "Times New Roman"])
        add(["楷体", "KaiTi", "楷体_GB2312", "KaiTi_GB2312", "华文楷体", "STKaiti", "方正楷体", "方正楷体简体", "标楷体", "DFKai-SB", "方正启体", "汉仪楷体"],
            ["Kaiti SC", "STKaiti", "Songti SC"])
        add(["仿宋", "FangSong", "仿宋_GB2312", "FangSong_GB2312", "华文仿宋", "STFangsong", "方正仿宋", "方正仿宋简体"], ["STFangsong", "Songti SC"])
        add(["隶书", "LiSu", "华文隶书", "STLiti", "方正隶书", "方正隶书简体", "汉仪隶书"], ["Libian SC", "Kaiti SC"])
        add(["幼圆", "YouYuan", "华文圆体", "方正幼圆", "方正少儿", "方正少儿简体", "汉仪中圆", "汉仪旗黑"], ["Yuanti SC", "PingFang SC"])
        add(["华文行楷", "STXingkai", "方正舒体", "FZShuTi", "方正行楷", "汉仪行楷", "华文行书"], ["Xingkai SC", "Kaiti SC"])
        add(["华文新魏", "STXinwei", "方正姚体", "FZYaoTi", "方正魏碑", "华文魏碑"], ["Weibei SC", "Kaiti SC"])
        add(["华文琥珀", "STHupo", "华文彩云", "STCaiyun", "方正卡通", "方正卡通简体", "汉仪娃娃篆", "方正胖娃", "方正胖娃简体", "站酷快乐体", "站酷酷黑", "华康娃娃体", "汉仪小麦体"],
            ["Wawati SC", "Yuanti SC", "PingFang SC"])
        add(["方正静蕾", "方正静蕾简体", "汉仪雪君体", "汉仪铸字童年体", "手写体", "方正硬笔楷书"], ["HanziPen SC", "Hannotate SC", "Kaiti SC"])
        add(["Calibri", "Calibri Light", "Segoe UI", "Segoe UI Light", "Segoe UI Semibold", "Aptos", "Aptos Display", "Aptos Narrow", "Corbel", "Candara",
             "Noto Sans", "Open Sans", "Lato", "Roboto", "Source Sans Pro", "Microsoft Sans Serif", "Tahoma", "Leelawadee", "Nirmala UI", "Ebrima", "Arial Nova"],
            ["Helvetica Neue", "Avenir Next"])
        add(["Century Gothic", "Montserrat", "Poppins", "Quicksand", "Nunito", "Raleway"], ["Avenir Next", "Futura", "Helvetica Neue"])
        add(["Franklin Gothic Medium", "Franklin Gothic Book", "Franklin Gothic Demi", "Agency FB", "Bahnschrift", "Haettenschweiler", "Impact", "Arial Narrow"],
            ["Avenir Next Condensed", "DIN Condensed", "Helvetica Neue"])
        add(["Cambria", "Cambria Math", "Constantia", "Century Schoolbook", "Century", "Bookman Old Style", "Book Antiqua", "Garamond", "EB Garamond",
             "Palatino Linotype", "Sitka", "Merriweather", "Playfair Display"], ["Georgia", "Palatino", "Times New Roman"])
        add(["Consolas", "Lucida Console", "Courier", "Cascadia Code", "Cascadia Mono", "Source Code Pro", "Monaco", "SF Mono"], ["Menlo", "Courier New"])
        add(["Comic Sans MS", "Kristen ITC", "Segoe Print", "KG Primary Penmanship", "Sassoon Primary", "Twinkl", "Berlin Sans FB", "Cooper Black",
             "Showcard Gothic", "Jokerman", "Ravie", "Snap ITC", "Chiller", "Gill Sans Ultra Bold"], ["Chalkboard SE", "Marker Felt", "Noteworthy"])
        add(["Segoe Script", "Lucida Handwriting", "Brush Script MT", "Freestyle Script", "Mistral", "Vladimir Script", "Edwardian Script ITC", "Kunstler Script"],
            ["Snell Roundhand", "Noteworthy", "Savoye LET"])
        add(["Arial Black", "Arial Rounded MT Bold"], ["Arial Rounded MT Bold", "Helvetica Neue"])
        add(["Gill Sans MT", "Gill Sans"], ["Gill Sans", "Helvetica Neue"])
        add(["Rockwell", "Rockwell Extra Bold", "Courier New"], ["American Typewriter", "Courier New"])
        return map
    }()

    /// Fonts the deck carries (`ppt/fonts`) are registered for this process; Apple fonts a deck will need are
    /// downloaded (waiting up to `wait` seconds, so the first page of an import already uses them).
    static func prepare(_ deck: ParsedDeck, wait: TimeInterval = 0) {
        for font in deck.fonts {
            guard let provider = CGDataProvider(data: font.data as CFData), let cg = CGFont(provider) else { continue }
            let name = (cg.postScriptName as String?) ?? font.typeface
            lock.lock(); let fresh = registered.insert(name).inserted; lock.unlock()
            guard fresh else { continue }
            var error: Unmanaged<CFError>?
            CTFontManagerRegisterGraphicsFont(cg, &error)
            lock.lock(); resolved = [:]; missing = []; lock.unlock()
        }
        var names = Set<String>()
        for slide in deck.slides {
            for element in slide.elements {
                guard case .text(_, let list, _) = element else { continue }
                for paragraph in list { for run in paragraph.runs { if let f = run.fontName { names.insert(f) }; if let f = run.eastAsianFont { names.insert(f) } } }
            }
        }
        var families = Set<String>()
        for name in names where !available(name) { families.formUnion(candidates(name)) }
        families = families.filter { !available($0) }
        lock.lock(); families.subtract(requested); requested.formUnion(families); lock.unlock()
        guard !families.isEmpty else { return }
        let group = DispatchGroup()
        for family in families {
            group.enter()
            let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
            var left = true
            CTFontDescriptorMatchFontDescriptorsWithProgressHandler([descriptor] as CFArray, nil) { state, _ in
                if state == .didFinish {
                    lock.lock(); resolved = [:]; missing = []; lock.unlock()
                    if left { left = false; group.leave() }
                }
                return true
            }
        }
        if wait > 0, !Thread.isMainThread { _ = group.wait(timeout: .now() + wait) }
    }

    private static func available(_ family: String) -> Bool {
        if UIFont(name: family, size: 12) != nil { return true }
        let lower = family.lowercased()
        return UIFont.familyNames.contains { $0.lowercased() == lower }
    }
    private static func candidates(_ name: String) -> [String] {
        let key = name.lowercased().trimmingCharacters(in: .whitespaces)
        if let list = aliases[key] { return list }
        // Unknown Chinese typefaces: go by the style word in the name.
        let hints: [(String, [String])] = [("仿宋", ["STFangsong", "Songti SC"]), ("宋", ["Songti SC"]), ("明", ["Songti SC"]), ("楷", ["Kaiti SC"]),
                                           ("隶", ["Libian SC", "Kaiti SC"]), ("圆", ["Yuanti SC"]), ("行", ["Xingkai SC"]), ("魏", ["Weibei SC"]),
                                           ("书", ["Xingkai SC", "Kaiti SC"]), ("手写", ["HanziPen SC"]), ("娃娃", ["Wawati SC"]), ("卡通", ["Wawati SC"]),
                                           ("童", ["Wawati SC"]), ("黑", ["PingFang SC"]), ("hei", ["PingFang SC"]), ("song", ["Songti SC"]), ("kai", ["Kaiti SC"])]
        for (word, families) in hints where key.contains(word) { return families }
        if key.contains("mono") || key.contains("code") { return ["Menlo"] }
        if key.contains("serif") && !key.contains("sans") { return ["Georgia"] }
        if key.contains("script") || key.contains("hand") { return ["Noteworthy"] }
        if name.unicodeScalars.contains(where: { $0.value >= 0x2E80 }) { return ["PingFang SC"] }
        return ["Helvetica Neue"]
    }
    /// The family (or font name) to use for a requested typeface; nil means none fits (use the system font).
    static func family(_ requested: String?) -> String? {
        guard let requested, !requested.isEmpty else { return nil }
        lock.lock()
        if let hit = resolved[requested] { lock.unlock(); return hit }
        let known = missing.contains(requested)
        lock.unlock()
        if known { return nil }
        var result: String?
        if available(requested) { result = requested }
        else { result = candidates(requested).first(where: available) }
        lock.lock()
        if let result { resolved[requested] = result } else { missing.insert(requested) }
        lock.unlock()
        return result
    }
    /// A font of `family` at `size`, with the traits it can do; the flags say what has to be faked.
    static func font(_ family: String?, size: CGFloat, bold: Bool, italic: Bool) -> (font: UIFont, fakeBold: Bool, fakeItalic: Bool) {
        var base: UIFont
        if let family, let named = UIFont(name: family, size: size) { base = named }
        else if let family {
            base = UIFont(descriptor: UIFontDescriptor(fontAttributes: [.family: family]), size: size)
        } else { base = UIFont.systemFont(ofSize: size) }
        var traits: UIFontDescriptor.SymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        guard !traits.isEmpty else { return (base, false, false) }
        if let descriptor = base.fontDescriptor.withSymbolicTraits(base.fontDescriptor.symbolicTraits.union(traits)) {
            let styled = UIFont(descriptor: descriptor, size: size)
            let got = styled.fontDescriptor.symbolicTraits
            // Some families "succeed" without a real bold / italic face: check what came back.
            return (styled, bold && !got.contains(.traitBold), italic && !got.contains(.traitItalic))
        }
        if bold, let descriptor = base.fontDescriptor.withSymbolicTraits(.traitBold) {
            return (UIFont(descriptor: descriptor, size: size), false, italic)
        }
        return (base, bold, italic)
    }
    /// A font for runs whose Latin and East Asian typefaces differ: Chinese characters fall through to the second.
    static func cascaded(latin: String?, eastAsian: String?, size: CGFloat, bold: Bool, italic: Bool) -> (font: UIFont, fakeBold: Bool, fakeItalic: Bool) {
        let primary = font(latin, size: size, bold: bold, italic: italic)
        let ea = family(eastAsian) ?? "PingFang SC"
        guard ea != latin else { return primary }
        let secondary = font(ea, size: size, bold: bold, italic: italic).font
        let descriptor = primary.font.fontDescriptor.addingAttributes([.cascadeList: [secondary.fontDescriptor]])
        return (UIFont(descriptor: descriptor, size: size), primary.fakeBold, primary.fakeItalic)
    }
}

// MARK: - Text

/// A text box laid out for drawing (page pixels, before the shape's rotation).
struct DeckTextLayout {
    var text: NSAttributedString
    /// Where the text is drawn (already moved for the anchor; may stick out of the box when text overflows).
    var rect: CGRect
    /// Extra rotation for vertical text (radians, about the box centre).
    var rotation: CGFloat = 0
    /// East Asian vertical layout (columns right to left).
    var vertical = false
    var box: CGRect

    /// Draws the text (the context is already rotated / placed for the shape).
    func draw(in context: CGContext) {
        context.saveGState()
        if rotation != 0 {
            context.translateBy(x: box.midX, y: box.midY); context.rotate(by: rotation); context.translateBy(x: -box.midX, y: -box.midY)
        }
        if vertical {
            context.textMatrix = .identity
            context.translateBy(x: rect.minX, y: rect.maxY); context.scaleBy(x: 1, y: -1)
            let setter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), CGPath(rect: CGRect(origin: .zero, size: rect.size), transform: nil),
                                                 [kCTFrameProgressionAttributeName: CTFrameProgression.rightToLeft.rawValue] as CFDictionary)
            CTFrameDraw(frame, context)
        } else {
            text.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
        context.restoreGState()
    }
    /// The area the drawn text covers (page pixels, unrotated), for sizing animation layers.
    var covered: CGRect {
        guard rotation != 0 else { return rect.union(box) }
        let t = CGAffineTransform(translationX: box.midX, y: box.midY).rotated(by: rotation).translatedBy(x: -box.midX, y: -box.midY)
        return rect.applying(t).union(box)
    }
}

enum DeckText {
    /// Lays out `paragraphs` in `frame`; paragraphs not in `shown` keep their place but are drawn clear.
    static func layout(_ paragraphs: [SlideParagraph], style: SlideShapeStyle?, frame: CGRect, scale: CGFloat, shown: Set<Int>?) -> DeckTextLayout {
        let insets = (style?.insets ?? [91440, 45720, 91440, 45720]).map { CGFloat($0) * scale }
        var rotation: CGFloat = 0, vertical = false
        var outer = frame
        switch style?.vertical {
        case "vert", "mongolianVert": rotation = .pi / 2
        case "vert270": rotation = -.pi / 2
        case "eaVert", "wordArtVert", "wordArtVertRtl": vertical = true
        default: break
        }
        if rotation != 0 {
            // Laid out in the box turned on its side, then rotated back.
            outer = CGRect(x: frame.midX - frame.height / 2, y: frame.midY - frame.width / 2, width: frame.height, height: frame.width)
        }
        let box = CGRect(x: outer.minX + insets[0], y: outer.minY + insets[1],
                         width: max(1, outer.width - insets[0] - insets[2]), height: max(1, outer.height - insets[1] - insets[3]))
        let wrap = style?.wrap ?? true
        func measure(_ text: NSAttributedString) -> CGSize {
            if vertical {
                let setter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
                let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(location: 0, length: 0),
                                                                        [kCTFrameProgressionAttributeName: CTFrameProgression.rightToLeft.rawValue] as CFDictionary,
                                                                        CGSize(width: CGFloat.greatestFiniteMagnitude, height: box.height), nil)
                return CGSize(width: ceil(size.width), height: box.height)
            }
            let r = text.boundingRect(with: CGSize(width: wrap ? box.width : .greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
                                      options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            return CGSize(width: ceil(r.width), height: ceil(r.height))
        }
        var factor: CGFloat = 1
        var text = attributed(paragraphs, scale: scale, factor: factor, shown: shown, vertical: vertical)
        var size = measure(text)
        // "Shrink text on overflow": PowerPoint saves its own scale, but substitute fonts can still run long.
        if style?.autofit == "norm", !vertical {
            while size.height > box.height * 1.03, factor > 0.45 {
                factor -= 0.05
                text = attributed(paragraphs, scale: scale, factor: factor, shown: shown, vertical: vertical)
                size = measure(text)
            }
        }
        var rect: CGRect
        if vertical {
            // Columns run right to left; the anchor picks the side (t = right).
            let spare = box.width - size.width
            let shift = style?.anchor == "b" ? 0 : style?.anchor == "ctr" ? spare / 2 : spare
            rect = CGRect(x: box.minX + shift, y: box.minY, width: max(size.width, 1), height: box.height)
        } else {
            let spare = box.height - size.height
            // Text taller than the box overflows past the anchor's edge, like PowerPoint (centred spills both ways).
            let drop = style?.anchor == "b" ? spare : style?.anchor == "ctr" ? spare / 2 : max(0, min(0, spare))
            var x = box.minX, width = box.width
            if !wrap, size.width > box.width {
                let align = paragraphs.first?.alignment ?? "l"
                width = size.width
                x = align == "ctr" ? box.midX - size.width / 2 : align == "r" ? box.maxX - size.width : box.minX
            }
            rect = CGRect(x: x, y: box.minY + drop, width: width, height: max(size.height, 1) + 2)
        }
        return DeckTextLayout(text: text, rect: rect, rotation: rotation, vertical: vertical, box: outer)
    }

    /// Run fonts in a symbol font (Wingdings, Symbol): shown as the Unicode marks they look like.
    private static func symbolFont(_ name: String?) -> Bool {
        guard let face = name?.lowercased() else { return false }
        return face.hasPrefix("wingdings") || face == "symbol" || face.hasPrefix("webdings") || face.hasPrefix("monotype sorts")
    }

    static func attributed(_ paragraphs: [SlideParagraph], scale: CGFloat, factor: CGFloat, shown: Set<Int>?, vertical: Bool = false) -> NSAttributedString {
        let pointPixels = scale * 12700 * factor
        let result = NSMutableAttributedString()
        for (index, paragraph) in paragraphs.enumerated() {
            let visible = shown?.contains(index) ?? true
            let style = NSMutableParagraphStyle()
            switch paragraph.alignment {
            case "ctr": style.alignment = .center
            case "r": style.alignment = .right
            case "just", "dist", "thaiDist", "justLow": style.alignment = .justified
            default: style.alignment = .left
            }
            let firstPoints = CGFloat(paragraph.runs.first?.points ?? paragraph.endPoints)
            let firstPixels = firstPoints * pointPixels
            switch paragraph.lineSpacing {
            case .percent(let p): style.lineHeightMultiple = CGFloat(max(0.5, p))
            case .points(let p): style.minimumLineHeight = CGFloat(p) * pointPixels; style.maximumLineHeight = CGFloat(p) * pointPixels
            case nil: break
            }
            func spacing(_ s: SlideSpacing?) -> CGFloat {
                switch s {
                case .percent(let p): return CGFloat(p) * firstPixels * 1.2
                case .points(let p): return CGFloat(p) * pointPixels
                case nil: return 0
                }
            }
            style.paragraphSpacingBefore = spacing(paragraph.spaceBefore)
            style.paragraphSpacing = spacing(paragraph.spaceAfter)
            let margin = max(0, CGFloat(paragraph.marginLeft) * scale)
            let first = max(0, CGFloat(paragraph.marginLeft + paragraph.indent) * scale)
            style.headIndent = margin
            style.firstLineHeadIndent = first
            style.defaultTabInterval = 914400 * scale
            style.tabStops = margin > first ? [NSTextTab(textAlignment: .left, location: margin)] : []
            style.lineBreakMode = .byWordWrapping
            if #available(iOS 14.0, *) { style.lineBreakStrategy = .standard }
            func attributes(_ run: SlideRun?, points: Double, overrideFont: String? = nil, colour: String? = nil, sizeShare: Double = 1) -> [NSAttributedString.Key: Any] {
                var size = CGFloat(points * sizeShare) * pointPixels
                let baseline = CGFloat(run?.baseline ?? 0)
                if baseline != 0 { size *= 0.66 }
                let latin = DeckFonts.family(overrideFont ?? run?.fontName)
                let made = DeckFonts.cascaded(latin: latin, eastAsian: run?.eastAsianFont, size: max(1, size), bold: run?.bold ?? false, italic: run?.italic ?? false)
                let colourValue = DeckRenderer.color(colour ?? run?.color ?? "000000")
                var a: [NSAttributedString.Key: Any] = [.font: made.font, .paragraphStyle: style,
                                                        .foregroundColor: visible ? colourValue : UIColor.clear]
                if vertical { a[NSAttributedString.Key(kCTVerticalFormsAttributeName as String)] = true; a[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = (visible ? colourValue : .clear).cgColor }
                guard let run, visible else { return a }
                if baseline != 0 { a[.baselineOffset] = baseline * size / 0.66 }
                if run.spacing != 0 { a[.kern] = CGFloat(run.spacing) * pointPixels }
                if run.underline { a[.underlineStyle] = NSUnderlineStyle.single.rawValue }
                if run.strike { a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
                if let h = run.highlight { a[.backgroundColor] = DeckRenderer.color(h) }
                if let outline = run.outline {
                    a[.strokeColor] = DeckRenderer.color(outline)
                    a[.strokeWidth] = -max(1, CGFloat(run.outlineWidth) * scale / max(1, size) * 100 * 2)
                } else if made.fakeBold {
                    a[.strokeColor] = colourValue
                    a[.strokeWidth] = -3.0
                }
                if made.fakeItalic { a[.obliqueness] = 0.2 }
                if let s = run.shadow {
                    let shadow = NSShadow()
                    let distance = CGFloat(s.distance) * scale, angle = CGFloat(s.direction) * .pi / 180
                    shadow.shadowOffset = CGSize(width: cos(angle) * distance, height: sin(angle) * distance)
                    shadow.shadowBlurRadius = CGFloat(s.blur) * scale
                    shadow.shadowColor = DeckRenderer.color(s.color)
                    a[.shadow] = shadow
                }
                return a
            }
            let start = result.length
            if let bullet = paragraph.bullet, let firstRun = paragraph.runs.first(where: { !$0.text.isEmpty }) {
                var a = attributes(firstRun, points: firstRun.points, overrideFont: bullet.font ?? firstRun.fontName,
                                   colour: bullet.color ?? firstRun.color, sizeShare: bullet.size)
                a[.underlineStyle] = nil; a[.strikethroughStyle] = nil; a[.backgroundColor] = nil
                result.append(NSAttributedString(string: bullet.text + (margin > first ? "\t" : " "), attributes: a))
            }
            for run in paragraph.runs {
                var text = run.text.replacingOccurrences(of: "\n", with: "\u{2028}").replacingOccurrences(of: "\u{0B}", with: "\u{2028}")
                var fontOverride: String?
                if symbolFont(run.fontName) {
                    text = text.map { PPTXReader.bulletCharacter(String($0), font: run.fontName) }.joined()
                    fontOverride = paragraph.runs.first(where: { !symbolFont($0.fontName) })?.fontName ?? "Helvetica Neue"
                }
                if run.caps { text = text.uppercased() }
                guard !text.isEmpty else { continue }
                result.append(NSAttributedString(string: text, attributes: attributes(run, points: run.points, overrideFont: fontOverride)))
            }
            if result.length == start {
                // An empty paragraph still takes a line of its own size.
                result.append(NSAttributedString(string: "\u{200B}", attributes: attributes(nil, points: paragraph.endPoints)))
            }
            if index < paragraphs.count - 1 {
                let last = result.attributes(at: result.length - 1, effectiveRange: nil)
                result.append(NSAttributedString(string: "\n", attributes: last))
            }
        }
        return result
    }
}
