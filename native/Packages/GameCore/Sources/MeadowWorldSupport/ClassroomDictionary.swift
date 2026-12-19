import Foundation

/// The offline English–Chinese dictionary behind "double-click a word in the notes → flash card": words with their
/// senses by part of speech, word forms (went → go), and phrases (look after, pick … up) found around a word.
/// Data: a trimmed ECDICT (MIT), one line per entry: `word \t senses joined by " | " \t exchange`.
public final class ClassroomDictionary {
    /// One part-of-speech line: "v." and its meanings ("登记", "预订").
    public struct Sense: Equatable {
        public var pos: String?
        public var meanings: [String]
    }
    public struct Entry: Equatable {
        public var word: String
        public var senses: [Sense]
    }
    /// A phrase found in the sentence: its dictionary form and the token positions it covers.
    public struct PhraseMatch: Equatable {
        public var phrase: String
        public var tokens: [Int]
    }

    private var raw: [String: (word: String, senses: String)] = [:]
    /// Word form → base form (went → go, apples → apple).
    private var bases: [String: String] = [:]
    /// First word of a phrase → the phrases' words.
    private var phrasesByFirst: [String: [[String]]] = [:]

    public init(tsv: String) {
        for line in tsv.split(separator: "\n", omittingEmptySubsequences: true) {
            let cols = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard cols.count >= 2 else { continue }
            let word = String(cols[0]), key = word.lowercased()
            if raw[key] == nil { raw[key] = (word, String(cols[1])) }
            if key.contains(" ") {
                let toks = key.split(separator: " ").map(String.init)
                phrasesByFirst[toks[0], default: []].append(toks)
            }
            if cols.count == 3 {
                // exchange: p:went/d:gone/i:going/3:goes/s:… (forms of this word); 0:go = this word's base.
                for item in cols[2].split(separator: "/") {
                    let kv = item.split(separator: ":", maxSplits: 1)
                    guard kv.count == 2 else { continue }
                    let tag = kv[0], value = String(kv[1]).lowercased()
                    if tag == "0" { if bases[key] == nil { bases[key] = value } }
                    else if ["p", "d", "i", "3", "s", "r", "t"].contains(tag), value != key, bases[value] == nil { bases[value] = key }
                }
            }
        }
    }
    public convenience init(contentsOf url: URL) throws { self.init(tsv: try String(contentsOf: url, encoding: .utf8)) }

    /// The base form of a word ("went" → "go"), or nil when it is already a base form / unknown.
    public func base(of word: String) -> String? {
        let key = word.lowercased()
        guard let b = bases[key], b != key, raw[b] != nil else { return nil }
        return b
    }
    /// Looks a word or phrase up as written, then by its base form.
    public func entry(_ text: String) -> Entry? {
        let key = text.lowercased().trimmingCharacters(in: .whitespaces)
        if let r = raw[key] { return Entry(word: r.word, senses: Self.senses(r.senses)) }
        if let b = base(of: key), let r = raw[b] { return Entry(word: r.word, senses: Self.senses(r.senses)) }
        return nil
    }
    /// "n. 书, 书籍 | v. 登记, 预订" → [n.: 书, 书籍], [v.: 登记, 预订].
    static func senses(_ s: String) -> [Sense] {
        s.components(separatedBy: " | ").compactMap { line in
            var text = line.trimmingCharacters(in: .whitespaces), pos: String?
            if let r = text.range(of: #"^[a-z]+\.(\s*&\s*[a-z]+\.)?\s*"#, options: .regularExpression) {
                pos = String(text[r]).trimmingCharacters(in: .whitespaces); text = String(text[r.upperBound...])
            }
            let meanings = text.components(separatedBy: CharacterSet(charactersIn: ",，;；"))
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !isUnfit($0) }
            return meanings.isEmpty ? nil : Sense(pos: pos, meanings: meanings)
        }
    }
    /// Sexual / vulgar meanings are never offered in a children's classroom: the meaning is dropped (the word keeps
    /// its other meanings: cock → 公鸡, seed → 种子), and a word or phrase with nothing else left is not offered at all.
    static let unfitTerms = ["阴茎", "阳物", "阳具", "阴道", "阴户", "阴部", "阴蒂", "阴毛", "阴囊", "生殖器", "性器", "睾丸", "精液", "射精",
                             "勃起", "性交", "交媾", "交合", "做爱", "性行为", "性欲", "手淫", "自慰", "卖淫", "妓女", "娼妓", "嫖", "淫",
                             "色情", "春药", "鸡巴", "屌", "肏", "操你", "他妈", "妈的", "婊子", "狗娘养", "贱人", "荡妇", "鸡奸", "奶子",
                             "屄", "私处", "下体", "口交", "肛交", "乱伦", "强奸", "性高潮"]
    static func isUnfit(_ meaning: String) -> Bool { unfitTerms.contains { meaning.contains($0) } }

    /// Phrases in the dictionary that include token `index` of the sentence, longest first. Tokens match as written
    /// or by base form (looked → look); up to two words may sit inside a phrase before its last word (pick it up).
    public func phrases(in tokens: [String], at index: Int) -> [PhraseMatch] {
        guard tokens.indices.contains(index) else { return [] }
        let forms = tokens.map { t -> Set<String> in
            let l = t.lowercased(); var s: Set<String> = [l]; if let b = base(of: l) { s.insert(b) }; return s
        }
        var found: [PhraseMatch] = []
        for start in max(0, index - 4)...index {
            for first in forms[start] {
                for phrase in phrasesByFirst[first] ?? [] {
                    if let used = match(phrase, forms: forms, from: start), used.contains(index) {
                        let r = raw[phrase.joined(separator: " ")]
                        // A phrase whose only meanings are unfit for class is not suggested.
                        if let r, Self.senses(r.senses).isEmpty { continue }
                        let m = PhraseMatch(phrase: r?.word ?? phrase.joined(separator: " "), tokens: used)
                        if !found.contains(m) { found.append(m) }
                    }
                }
            }
        }
        return found.sorted { $0.tokens.count == $1.tokens.count ? $0.tokens[0] < $1.tokens[0] : $0.tokens.count > $1.tokens.count }
    }
    private func match(_ phrase: [String], forms: [Set<String>], from start: Int) -> [Int]? {
        var used = [start], at = start + 1
        for (k, word) in phrase.enumerated().dropFirst() {
            // The last word may come after up to two others (separable verbs: pick it up, turn the light off).
            let gap = k == phrase.count - 1 ? 2 : 0
            let upper = min(at + gap, forms.count - 1)
            guard at <= upper, let hit = (at...upper).first(where: { forms[$0].contains(word) }) else { return nil }
            used.append(hit); at = hit + 1
        }
        return used
    }

    /// Senses ordered for a part of speech found in the sentence ("verb" first for "book a room").
    public static func ranked(_ senses: [Sense], preferring lexicalClass: String?) -> [Sense] {
        guard let lexicalClass, let tags = posTags[lexicalClass] else { return senses }
        let hit = senses.filter { s in s.pos.map { p in tags.contains { p.hasPrefix($0) } } ?? false }
        return hit + senses.filter { !hit.contains($0) }
    }
    /// NaturalLanguage lexical classes → ECDICT part-of-speech prefixes.
    static let posTags: [String: [String]] = [
        "Noun": ["n."], "Verb": ["v.", "vt.", "vi."], "Adjective": ["a.", "adj."], "Adverb": ["ad.", "adv."],
        "Preposition": ["prep."], "Pronoun": ["pron."], "Conjunction": ["conj."], "Interjection": ["int.", "interj."],
        "Determiner": ["art.", "det."], "Number": ["num."],
    ]

    /// Trims whitespace/surrounding sentence punctuation and collapses internal runs of whitespace.
    public static func normalizedTerm(_ raw: String) -> String {
        let trimChars = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,!?;:\"'()[]{}“”‘’。，！？；：（）【】"))
        let cleaned = raw.trimmingCharacters(in: trimChars)
        return cleaned.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Lowercased comparison key treating hyphens/underscores/repeated spaces uniformly (`"ice-cream"` ↔ `"ice cream"`).
    public static func matchableKey(_ raw: String) -> String {
        let mapped = raw.lowercased().map { ($0 == "-" || $0 == "_") ? Character(" ") : $0 }
        return String(mapped).components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Finds a flashcard in `cards` for the word at `index` inside `tokens`.
    /// Multi-word compounds/phrases around `index` (longest first, whether in the dictionary or only in `cards`) are
    /// matched before single-word cards so clicking either word of `"ice cream"` picks `"ice cream"`.
    public static func matchingFlashcard(tokens: [String], at index: Int, cards: [(index: Int, english: String)], dictionary: ClassroomDictionary?) -> Int? {
        guard tokens.indices.contains(index), !cards.isEmpty else { return nil }
        let prepared = cards.map { (index: $0.index, exact: $0.english.lowercased(), key: matchableKey($0.english)) }
        func findHit(_ candidates: [String]) -> Int? {
            for c in candidates {
                let low = c.lowercased()
                if let hit = prepared.first(where: { $0.exact == low }) { return hit.index }
            }
            for c in candidates {
                let k = matchableKey(c)
                if !k.isEmpty, let hit = prepared.first(where: { $0.key == k }) { return hit.index }
            }
            return nil
        }

        let forms: [[String]] = tokens.map { tok in
            let l = tok.lowercased()
            if let b = dictionary?.base(of: l), b != l { return [l, b] }
            return [l]
        }
        let maxSpan = min(6, tokens.count)
        let dictPhrases = dictionary?.phrases(in: tokens, at: index) ?? []

        if maxSpan >= 2 {
            for len in stride(from: maxSpan, through: 2, by: -1) {
                var candidates: [String] = []
                for m in dictPhrases where m.tokens.count == len {
                    candidates.append(m.phrase)
                }
                let lo = max(0, index - len + 1), hi = min(index, tokens.count - len)
                if lo <= hi {
                    for start in lo...hi {
                        let slice = forms[start..<(start + len)]
                        if len <= 4 {
                            var built = [""]
                            for opts in slice {
                                built = built.flatMap { prefix in opts.map { prefix.isEmpty ? $0 : "\(prefix) \($0)" } }
                            }
                            candidates.append(contentsOf: built)
                        } else {
                            candidates.append(slice.map { $0[0] }.joined(separator: " "))
                            if let lastBase = slice.last?.last {
                                candidates.append((slice.dropLast().map { $0[0] } + [lastBase]).joined(separator: " "))
                            }
                            candidates.append(slice.map { $0.last ?? $0[0] }.joined(separator: " "))
                        }
                    }
                }
                if let hit = findHit(candidates) { return hit }
            }
        }
        // Longer dictionary gapped phrases (>6 words, if ever present).
        if let hit = findHit(dictPhrases.filter { $0.tokens.count > maxSpan }.map(\.phrase)) { return hit }
        // Single-word matches stay exact (case-insensitive) so inflected forms like "went" are never turned into "go".
        return findHit([tokens[index].lowercased()])
    }

    /// Finds an existing flashcard matching an explicitly highlighted text selection (no single-word lemmatization).
    public static func matchingFlashcard(selection: String, cards: [(index: Int, english: String)], dictionary: ClassroomDictionary?) -> Int? {
        let cleaned = normalizedTerm(selection)
        guard !cleaned.isEmpty, !cards.isEmpty else { return nil }
        let prepared = cards.map { (index: $0.index, exact: $0.english.lowercased(), key: matchableKey($0.english)) }
        let low = cleaned.lowercased()
        if let hit = prepared.first(where: { $0.exact == low }) { return hit.index }
        let k = matchableKey(cleaned)
        if !k.isEmpty, let hit = prepared.first(where: { $0.key == k }) { return hit.index }
        return nil
    }

    private struct WordToken {
        var word: String
        var range: Range<String.Index>
    }

    private static func isASCIILetter(_ c: Character) -> Bool {
        guard c.isASCII, let s = c.unicodeScalars.first else { return false }
        return (65...90).contains(s.value) || (97...122).contains(s.value)
    }

    private static func isApostrophe(_ c: Character) -> Bool {
        c == "'" || c == "\u{2019}"
    }

    private static func wordTokens(in text: String) -> [WordToken] {
        var tokens: [WordToken] = []
        var i = text.startIndex
        while i < text.endIndex {
            guard isASCIILetter(text[i]) else { i = text.index(after: i); continue }
            let start = i
            while i < text.endIndex {
                if isASCIILetter(text[i]) {
                    i = text.index(after: i)
                } else if isApostrophe(text[i]) {
                    let next = text.index(after: i)
                    if next < text.endIndex, isASCIILetter(text[next]) {
                        i = text.index(after: next)
                    } else {
                        break
                    }
                } else {
                    break
                }
            }
            tokens.append(WordToken(word: String(text[start..<i]), range: start..<i))
        }
        return tokens
    }

    /// Finds non-overlapping character ranges in `text` whose word or phrase matches a flashcard in `cards`.
    /// Single-word matches are strictly exact (case-insensitive, no lemmatization: "went" does not match "go");
    /// multi-word compounds/phrases match longest-first within the same clause (hyphen/space equivalent, plus
    /// dictionary phrases and inflected compounds such as "ice creams" → "ice cream" or "pick it up" → "pick up").
    public static func flashcardRanges(
        in text: String,
        cards: [String],
        dictionary: ClassroomDictionary?
    ) -> [Range<String.Index>] {
        guard !text.isEmpty, !cards.isEmpty else { return [] }
        let tokens = wordTokens(in: text)
        guard !tokens.isEmpty else { return [] }

        var singleKeys = Set<String>()
        var multiKeysByLength: [Int: Set<String>] = [:]
        var maxMultiLength = 0
        for raw in cards {
            let key = matchableKey(raw)
            guard !key.isEmpty else { continue }
            let count = key.split(separator: " ").count
            if count == 1 {
                singleKeys.insert(key)
            } else {
                multiKeysByLength[count, default: []].insert(key)
                if count > maxMultiLength { maxMultiLength = count }
            }
        }

        var claimed = Array(repeating: false, count: tokens.count)
        var ranges: [Range<String.Index>] = []

        func crossesBoundary(_ from: Int, _ to: Int) -> Bool {
            let between = text[tokens[from].range.upperBound..<tokens[to].range.lowerBound]
            return between.contains { ch in
                ch == "\n" || ch == "\r" || ch == "." || ch == "!" || ch == "?" || ch == ";"
                    || ch == "," || ch == ":" || ch == "。" || ch == "！" || ch == "？"
                    || ch == "；" || ch == "，" || ch == "："
            }
        }

        if maxMultiLength >= 2 {
            let tokenStrings = tokens.map(\.word)
            let forms: [[String]] = tokenStrings.map { tok in
                let l = tok.lowercased()
                if let b = dictionary?.base(of: l), b != l { return [l, b] }
                return [l]
            }
            let maxSpan = min(maxMultiLength, min(8, tokens.count))
            if maxSpan >= 2 {
                for len in stride(from: maxSpan, through: 2, by: -1) {
                    guard let keys = multiKeysByLength[len], !keys.isEmpty else { continue }
                    for start in 0...(tokens.count - len) {
                        let end = start + len - 1
                        if (start...end).contains(where: { claimed[$0] }) { continue }
                        if (start..<end).contains(where: { crossesBoundary($0, $0 + 1) }) { continue }
                        let slice = forms[start..<(start + len)]
                        var candidates: [String] = []
                        if len <= 4 {
                            var built = [""]
                            for opts in slice {
                                built = built.flatMap { prefix in opts.map { prefix.isEmpty ? $0 : "\(prefix) \($0)" } }
                            }
                            candidates = built
                        } else {
                            candidates.append(slice.map { $0[0] }.joined(separator: " "))
                            if let lastBase = slice.last?.last {
                                candidates.append((slice.dropLast().map { $0[0] } + [lastBase]).joined(separator: " "))
                            }
                            candidates.append(slice.map { $0.last ?? $0[0] }.joined(separator: " "))
                        }
                        if candidates.contains(where: { keys.contains(matchableKey($0)) }) {
                            for idx in start...end { claimed[idx] = true }
                            ranges.append(tokens[start].range.lowerBound..<tokens[end].range.upperBound)
                        }
                    }
                }
            }
            if let dictionary {
                let allMultiKeys = multiKeysByLength.values.reduce(into: Set<String>()) { $0.formUnion($1) }
                for start in 0..<tokens.count where !claimed[start] {
                    for m in dictionary.phrases(in: tokenStrings, at: start) where m.tokens.first == start && m.tokens.count >= 2 {
                        guard allMultiKeys.contains(matchableKey(m.phrase)) else { continue }
                        guard !m.tokens.contains(where: { claimed[$0] }) else { continue }
                        guard !(0..<(m.tokens.count - 1)).contains(where: { crossesBoundary(m.tokens[$0], m.tokens[$0 + 1]) }) else { continue }
                        let contiguous = (0..<(m.tokens.count - 1)).allSatisfy { m.tokens[$0 + 1] == m.tokens[$0] + 1 }
                        for idx in m.tokens { claimed[idx] = true }
                        if contiguous, let first = m.tokens.first, let last = m.tokens.last {
                            ranges.append(tokens[first].range.lowerBound..<tokens[last].range.upperBound)
                        } else {
                            for idx in m.tokens { ranges.append(tokens[idx].range) }
                        }
                        break
                    }
                }
            }
        }

        if !singleKeys.isEmpty {
            for (idx, tok) in tokens.enumerated() where !claimed[idx] {
                if singleKeys.contains(tok.word.lowercased()) {
                    claimed[idx] = true
                    ranges.append(tok.range)
                }
            }
        }

        return ranges.sorted { $0.lowerBound < $1.lowerBound }
    }
}
