import XCTest
@testable import MeadowWorldSupport

final class DictionaryTests: XCTestCase {
    /// The dictionary bundled with the app (trimmed ECDICT).
    static let shared: ClassroomDictionary = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../ClassroomProbe/Resources/ecdict-classroom.tsv").standardized
        return try! ClassroomDictionary(contentsOf: url)
    }()
    func testWordsFormsAndSenses() throws {
        let d = Self.shared
        XCTAssertEqual(d.base(of: "went"), "go")
        XCTAssertEqual(d.base(of: "apples"), "apple")
        XCTAssertNil(d.base(of: "go"))
        let book = try XCTUnwrap(d.entry("book"))
        XCTAssertEqual(book.senses.first?.pos, "n.")
        // "She can book a room": a verb, so the verb senses come first.
        let ranked = ClassroomDictionary.ranked(book.senses, preferring: "Verb")
        XCTAssertEqual(ranked.first?.pos, "v."); XCTAssertTrue(ranked.first?.meanings.contains("预订") ?? false)
        XCTAssertEqual(d.entry("Went")?.word, "go")  // looked up by base form
    }
    func testUnfitMeaningsAreNeverOffered() throws {
        let d = Self.shared
        // Only the clean meaning is left: "Silly Willy" must not show the slang one.
        let willy = try XCTUnwrap(d.entry("willy")).senses.flatMap(\.meanings)
        XCTAssertFalse(willy.contains { ClassroomDictionary.isUnfit($0) })
        XCTAssertTrue(willy.contains { $0.contains("柳树") })
        XCTAssertTrue(try XCTUnwrap(d.entry("seed")).senses.flatMap(\.meanings).contains("种子"))
        XCTAssertFalse(try XCTUnwrap(d.entry("seed")).senses.flatMap(\.meanings).contains { ClassroomDictionary.isUnfit($0) })
        XCTAssertTrue(d.entry("penis")?.senses.isEmpty ?? true)
        // A phrase with only unfit meanings is not suggested.
        XCTAssertFalse(d.phrases(in: ["a", "blow", "job"], at: 2).contains { $0.phrase == "blow job" })
    }
    func testPhrasesAroundAWord() {
        let d = Self.shared
        let s1 = ["She", "looked", "after", "her", "little", "brother"]
        XCTAssertEqual(d.phrases(in: s1, at: 2).first?.phrase, "look after")
        XCTAssertEqual(d.phrases(in: s1, at: 2).first?.tokens, [1, 2])
        let s2 = ["Please", "pick", "it", "up", "now"]
        XCTAssertTrue(d.phrases(in: s2, at: 3).contains { $0.phrase == "pick up" && $0.tokens == [1, 3] })
        let s3 = ["They", "took", "part", "in", "the", "race"]
        XCTAssertEqual(d.phrases(in: s3, at: 2).first?.phrase, "take part in")
        XCTAssertTrue(d.phrases(in: ["a", "red", "apple"], at: 2).isEmpty)
    }
    func testParsesSensesFromALine() {
        let d = ClassroomDictionary(tsv: "book\tn. 书, 书籍 | v. 登记；预订\ts:books/d:booked\nlook after\t照顾, 关心\t\n")
        XCTAssertEqual(d.entry("booked")?.senses, [.init(pos: "n.", meanings: ["书", "书籍"]), .init(pos: "v.", meanings: ["登记", "预订"])])
        XCTAssertEqual(d.phrases(in: ["look", "after", "it"], at: 0).first?.phrase, "look after")
    }

    func testCompoundFlashcardMatchesEitherWordAndSelection() {
        let d = Self.shared
        let cards = [(0, "ice"), (1, "ice cream"), (2, "teddy bear"), (3, "pick up")]
        // Clicking either "ice" or "cream" picks "ice cream" over single-word "ice".
        let s1 = ["I", "want", "ice", "cream", "now"]
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(tokens: s1, at: 2, cards: cards, dictionary: d), 1)
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(tokens: s1, at: 3, cards: cards, dictionary: d), 1)
        // Inflected compound ("ice creams") and single-word fallback ("Put ice in it").
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(tokens: ["Two", "ice", "creams"], at: 1, cards: cards, dictionary: d), 1)
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(tokens: ["Put", "ice", "in"], at: 1, cards: cards, dictionary: d), 0)
        // Custom compound not in dictionary phrases ("teddy bear"): still matches from either word!
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(tokens: ["My", "teddy", "bear"], at: 1, cards: cards, dictionary: nil), 2)
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(tokens: ["My", "teddy", "bear"], at: 2, cards: cards, dictionary: nil), 2)
        // Separable dictionary verb phrase.
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(tokens: ["Pick", "it", "up"], at: 0, cards: cards, dictionary: d), 3)
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(tokens: ["Pick", "it", "up"], at: 2, cards: cards, dictionary: d), 3)
        // Hyphenated / selected text.
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(selection: "  Ice-cream. ", cards: cards, dictionary: d), 1)
        XCTAssertEqual(ClassroomDictionary.normalizedTerm(" \"ice cream!\" "), "ice cream")
    }

    func testSingleWordMatchingDoesNotLemmatizeInflections() {
        let d = Self.shared
        let baseCards = [(0, "go"), (1, "apple"), (2, "run")]
        XCTAssertNil(ClassroomDictionary.matchingFlashcard(tokens: ["She", "went", "home"], at: 1, cards: baseCards, dictionary: d))
        XCTAssertNil(ClassroomDictionary.matchingFlashcard(tokens: ["Two", "apples"], at: 1, cards: baseCards, dictionary: d))
        XCTAssertNil(ClassroomDictionary.matchingFlashcard(selection: "went", cards: baseCards, dictionary: d))
        XCTAssertNil(ClassroomDictionary.matchingFlashcard(selection: "running", cards: baseCards, dictionary: d))
        // Exact match on inflected form still hits.
        let inflectedCards = [(0, "went"), (1, "apples")]
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(tokens: ["She", "went", "home"], at: 1, cards: inflectedCards, dictionary: d), 0)
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(selection: "Went.", cards: inflectedCards, dictionary: d), 0)
        XCTAssertEqual(ClassroomDictionary.matchingFlashcard(selection: "apples", cards: inflectedCards, dictionary: d), 1)
    }

    func testFlashcardRangesHighlightsExactWordsCompoundsAndSeparablePhrases() {
        let d = Self.shared
        let cards = ["go", "went", "ice", "ice cream", "pick up", "don't"]
        let text = "The bubble went by an ice-cream truck.\nPick it up! I don't like ice.\nCream is cold, ice, cream."
        let matched = ClassroomDictionary.flashcardRanges(in: text, cards: cards, dictionary: d).map { String(text[$0]) }
        XCTAssertEqual(matched, ["went", "ice-cream", "Pick", "up", "don't", "ice", "ice"])

        // Inflected single word does NOT highlight a base-only card.
        let goOnly = "She went to school and will go home."
        let goMatched = ClassroomDictionary.flashcardRanges(in: goOnly, cards: ["go"], dictionary: d).map { String(goOnly[$0]) }
        XCTAssertEqual(goMatched, ["go"])

        // Inflected compound matches the compound card as one range.
        let creams = "Two ice creams please."
        let creamsMatched = ClassroomDictionary.flashcardRanges(in: creams, cards: ["ice cream", "ice"], dictionary: d).map { String(creams[$0]) }
        XCTAssertEqual(creamsMatched, ["ice creams"])
    }
}
