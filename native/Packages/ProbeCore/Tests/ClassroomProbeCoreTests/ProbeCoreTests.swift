import XCTest
@testable import ClassroomProbeCore
import ZIPFoundation

final class ProbeCoreTests: XCTestCase {
    func testPauseReasonsRemainIndependentAndTimeFreezes() {
        var state = ProbeState()
        state.setPause(.notes, enabled: true)
        state.setPause(.notes, enabled: false)
        XCTAssertEqual(state.pauseReasons, [.manual])
        state.advanceClock(by: 13)
        XCTAssertEqual(state.remainingSeconds, 30)
        state.toggleManualPause()
        state.advanceClock(by: 13)
        XCTAssertEqual(state.remainingSeconds, 17)
        state.setPause(.notes, enabled: true)
        state.advanceClock(by: 100)
        state.setPause(.notes, enabled: false)
        XCTAssertEqual(state.remainingSeconds, 17)
    }

    func testBackupRoundTripIncludesAssetsButRestoresPaused() throws {
        var state = ProbeState()
        state.pageCount = 3
        state.pageIndex = 2
        state.selectedPlayerID = 7
        state.awardCoins()
        state.toggleManualPause()
        state.advanceClock(by: 13)
        let backup = ProbeBackup(state: state, pptxData: Data([1, 2, 3]), sourceName: "fixture.pptx",
                                 editedNotes: [2: "PRIVATE-NOTES"])
        let restored = try ProbeBackup.decoded(backup.encoded())
        XCTAssertEqual(restored.state.players[6].coins, 10)
        XCTAssertEqual(restored.state.pageIndex, 2)
        XCTAssertEqual(restored.state.remainingSeconds, 17)
        XCTAssertEqual(restored.state.pauseReasons, [.manual])
        XCTAssertEqual(restored.editedNotes[2], "PRIVATE-NOTES")
        XCTAssertEqual(restored.pptxData, Data([1, 2, 3]))
        let publicJSON = try JSONEncoder().encode(restored.state.publicSnapshot)
        XCTAssertFalse(String(decoding: publicJSON, as: UTF8.self).contains("PRIVATE-NOTES"))
    }

    func testInvalidBackupIsRejectedBeforeUse() throws {
        var state = ProbeState()
        state.players[0].coins = -1
        let backup = ProbeBackup(state: state, pptxData: nil, sourceName: nil, editedNotes: [:])
        XCTAssertThrowsError(try ProbeBackup.decoded(backup.encoded()))
        state.players[0].coins = 0
        state.players[0].score = Int.min
        XCTAssertThrowsError(try ProbeBackup.decoded(ProbeBackup(state: state, pptxData: nil, sourceName: nil, editedNotes: [:]).encoded()))
    }

    func testActualPPTXOrderImagesEmptyAndLongNotes() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "sample", withExtension: "pptx", subdirectory: "Fixtures"))
        let deck = try PPTXReader.read(Data(contentsOf: url))
        XCTAssertEqual(deck.slides.count, 3)
        XCTAssertTrue(deck.slides[0].plainText.hasPrefix("图文测试页"))
        XCTAssertTrue(deck.slides[1].plainText.hasPrefix("空备注测试页"))
        XCTAssertTrue(deck.slides[2].plainText.hasPrefix("长备注测试页"))
        XCTAssertTrue(deck.slides[0].notes.contains("PRIVATE-FIXTURE-8642"))
        XCTAssertEqual(deck.slides[1].notes, "")
        XCTAssertEqual(deck.slides[2].notes, String(repeating: "教师测试长备注。", count: 400))
        XCTAssertEqual(deck.slides[0].elements.filter { if case .image = $0 { return true }; return false }.count, 1)
    }

    /// A template-made deck: the look lives in the theme, master and layout, not on the slide.
    func testThemeMasterAndLayoutStylingIsInherited() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "themed", withExtension: "pptx", subdirectory: "Fixtures"))
        let slide = try XCTUnwrap(PPTXReader.read(Data(contentsOf: url)).slides.first)
        // Background from the layout (tx1 → dk1), not white.
        XCTAssertEqual(slide.background, "2B2147")
        XCTAssertEqual(slide.elements.count, 3)
        // The master's decorative band comes first, in accent2, and animations never target it.
        guard case .shape(let band, "rect", "E0533D") = slide.elements[0] else { return XCTFail("master band") }
        XCTAssertEqual(band.y, 6600000); XCTAssertEqual(slide.elementIDs[0], -1)
        // Title: position from the layout, colour from the layout list style (bg1 → white), size/bold/font from the master.
        guard case .text(let title, let titleText, _) = slide.elements[1] else { return XCTFail("title") }
        XCTAssertEqual(title.x, 700000); XCTAssertEqual(title.y, 1800000)
        let titleRun = try XCTUnwrap(titleText.first?.runs.first)
        XCTAssertEqual(titleRun.color, "FFFFFF"); XCTAssertEqual(titleRun.points, 44); XCTAssertTrue(titleRun.bold)
        XCTAssertEqual(titleRun.fontName, "Georgia"); XCTAssertEqual(titleText.first?.alignment, "l")
        XCTAssertEqual(slide.styles[1]?.anchor, "b")
        // A shape inside a group: placed through the group transform, theme colours with lumMod, outline and anchor.
        guard case .text(let card, let cardText, _) = slide.elements[2] else { return XCTFail("card") }
        XCTAssertEqual(card.x, 2000000); XCTAssertEqual(card.y, 4000000); XCTAssertEqual(card.width, 1000000)
        let style = try XCTUnwrap(slide.styles[2])
        XCTAssertEqual(style.kind, "roundRect"); XCTAssertEqual(style.fill, "352E53"); XCTAssertEqual(style.line, "E0A526")
        XCTAssertEqual(style.lineWidth, 25400); XCTAssertEqual(style.anchor, "ctr"); XCTAssertEqual(style.insets, [0, 0, 0, 0])
        XCTAssertEqual(cardText.first?.runs.first?.color, "F3F0FA"); XCTAssertEqual(cardText.first?.runs.first?.points, 18)
    }

    func testUnsafePathBadZipAndDTDRejected() throws {
        XCTAssertThrowsError(try PPTXReader.resolve(owner: "ppt/slides/slide1.xml", target: "../../../outside.xml"))
        XCTAssertThrowsError(try PPTXReader.read(Data("not a zip".utf8)))
        XCTAssertThrowsError(try XMLTree.read(Data("<!DOCTYPE a><a/>".utf8), part: "test.xml"))
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "sample", withExtension: "pptx", subdirectory: "Fixtures"))
        var damaged = Array(try Data(contentsOf: fixture))
        var changed = false
        for offset in 0..<(damaged.count - 46) {
            guard Array(damaged[offset..<(offset + 4)]) == [0x50, 0x4b, 0x01, 0x02] else { continue }
            let length = Int(damaged[offset + 28]) + Int(damaged[offset + 29]) * 256
            guard offset + 46 + length <= damaged.count else { continue }
            let name = String(decoding: damaged[(offset + 46)..<(offset + 46 + length)], as: UTF8.self)
            if name == "ppt/presentation.xml" {
                damaged[offset + 16] ^= 1 // Corrupt only the central-directory CRC.
                changed = true
                break
            }
        }
        XCTAssertTrue(changed)
        XCTAssertThrowsError(try PPTXReader.read(Data(damaged)))
    }

    func testNotesExcludeSlideNumberAndFooter() throws {
        let xml = """
        <p:notes xmlns:p="urn:p" xmlns:a="urn:a"><p:sp><p:ph type="body"/><a:p><a:r><a:t>Teacher note</a:t></a:r></a:p></p:sp><p:sp><p:ph type="sldNum"/><a:p><a:r><a:t>999</a:t></a:r></a:p></p:sp></p:notes>
        """
        XCTAssertEqual(PPTXReader.extractNotes(try XMLTree.read(Data(xml.utf8), part: "notes.xml")), "Teacher note")
        let styled = """
        <p:notes xmlns:p="urn:p" xmlns:a="urn:a"><p:sp><p:ph type="body"/><a:p><a:r><a:t>先读</a:t></a:r><a:r><a:rPr b="1"/><a:t>重点</a:t></a:r><a:r><a:rPr b="1"/><a:t>词</a:t></a:r><a:r><a:t>，再</a:t></a:r><a:r><a:rPr u="sng"/><a:t>划线</a:t></a:r><a:r><a:rPr u="none"/><a:t>结束</a:t></a:r></a:p></p:sp></p:notes>
        """
        XCTAssertEqual(PPTXReader.extractNotes(try XMLTree.read(Data(styled.utf8), part: "notes.xml")), "先读**重点词**，再__划线__结束")
    }

    func testAnimationBuildClicksEntryParagraphsAndTransition() throws {
        // Shape 3 fades in by itself, then click 1 flies shape 4 in from the left with its 2nd bullet zooming
        // in 0.5 s after it, click 2 wipes bullets 0–1 in from the bottom; shape 5 spins (emphasis) on click 2 too.
        let xml = """
        <p:sld xmlns:p="urn:p" xmlns:a="urn:a"><p:cSld><p:spTree/></p:cSld>
        <mc:AlternateContent xmlns:mc="urn:mc"><mc:Choice><p:transition spd="slow" p14:dur="1200" xmlns:p14="urn:p14"><p:push dir="u"/></p:transition></mc:Choice>
        <mc:Fallback><p:transition spd="slow"><p:push dir="u"/></p:transition></mc:Fallback></mc:AlternateContent>
        <p:timing><p:tnLst><p:par><p:cTn id="1" dur="indefinite" nodeType="tmRoot"><p:childTnLst>
        <p:seq concurrent="1" nextAc="seek"><p:cTn id="2" dur="indefinite" nodeType="mainSeq"><p:childTnLst>
          <p:par><p:cTn id="3" fill="hold"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>
            <p:par><p:cTn id="4" fill="hold"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>
              <p:par><p:cTn id="5" presetID="10" presetClass="entr" presetSubtype="0" fill="hold" nodeType="afterEffect"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>
                <p:set><p:cBhvr><p:cTn id="6" dur="1"/><p:tgtEl><p:spTgt spid="3"/></p:tgtEl></p:cBhvr></p:set>
                <p:animEffect transition="in" filter="fade"><p:cBhvr><p:cTn id="7" dur="750"/><p:tgtEl><p:spTgt spid="3"/></p:tgtEl></p:cBhvr></p:animEffect>
              </p:childTnLst></p:cTn></p:par>
            </p:childTnLst></p:cTn></p:par>
          </p:childTnLst></p:cTn></p:par>
          <p:par><p:cTn id="8" fill="hold"><p:stCondLst><p:cond delay="indefinite"/></p:stCondLst><p:childTnLst>
            <p:par><p:cTn id="9" fill="hold"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>
              <p:par><p:cTn id="10" presetID="2" presetClass="entr" presetSubtype="8" fill="hold" nodeType="clickEffect"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>
                <p:anim><p:cBhvr><p:cTn id="11" dur="500"/><p:tgtEl><p:spTgt spid="4"/></p:tgtEl></p:cBhvr></p:anim>
              </p:childTnLst></p:cTn></p:par>
            </p:childTnLst></p:cTn></p:par>
            <p:par><p:cTn id="12" fill="hold"><p:stCondLst><p:cond delay="500"/></p:stCondLst><p:childTnLst>
              <p:par><p:cTn id="13" presetID="53" presetClass="entr" presetSubtype="16" fill="hold" nodeType="afterEffect"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>
                <p:anim><p:cBhvr><p:cTn id="14" dur="400"/><p:tgtEl><p:spTgt spid="6"><p:txEl><p:pRg st="1" end="1"/></p:txEl></p:spTgt></p:tgtEl></p:cBhvr></p:anim>
              </p:childTnLst></p:cTn></p:par>
            </p:childTnLst></p:cTn></p:par>
          </p:childTnLst></p:cTn></p:par>
          <p:par><p:cTn id="15" fill="hold"><p:stCondLst><p:cond delay="indefinite"/></p:stCondLst><p:childTnLst>
            <p:par><p:cTn id="16" fill="hold"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>
              <p:par><p:cTn id="17" presetID="22" presetClass="entr" presetSubtype="4" fill="hold" nodeType="clickEffect"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>
                <p:animEffect transition="in" filter="wipe(up)"><p:cBhvr><p:cTn id="18" dur="500"/><p:tgtEl><p:spTgt spid="6"><p:txEl><p:pRg st="0" end="1"/></p:txEl></p:spTgt></p:tgtEl></p:cBhvr></p:animEffect>
              </p:childTnLst></p:cTn></p:par>
              <p:par><p:cTn id="19" presetID="8" presetClass="emph" presetSubtype="0" fill="hold" nodeType="withEffect"><p:stCondLst><p:cond delay="250"/></p:stCondLst><p:childTnLst>
                <p:animRot by="21600000"><p:cBhvr><p:cTn id="20" dur="2000"/><p:tgtEl><p:spTgt spid="5"/></p:tgtEl></p:cBhvr></p:animRot>
              </p:childTnLst></p:cTn></p:par>
            </p:childTnLst></p:cTn></p:par>
          </p:childTnLst></p:cTn></p:par>
        </p:childTnLst></p:cTn></p:seq></p:childTnLst></p:cTn></p:par></p:tnLst></p:timing></p:sld>
        """
        let root = try XMLTree.read(Data(xml.utf8), part: "slide.xml")
        var warnings: [String] = []
        let build = PPTXAnimations.build(root, warnings: &warnings)
        XCTAssertEqual(build.entry.count, 1)
        XCTAssertEqual(build.entry[0].target, SlideAnimationTarget(shapeID: 3))
        XCTAssertEqual(build.entry[0].style, "fade"); XCTAssertEqual(build.entry[0].duration, 0.75, accuracy: 1e-9)
        XCTAssertEqual(build.clicks.count, 2)
        XCTAssertEqual(build.clicks[0].map(\.style), ["fly", "zoom"])
        XCTAssertEqual(build.clicks[0][0].direction, "left")
        XCTAssertEqual(build.clicks[0][1].target, SlideAnimationTarget(shapeID: 6, paragraphs: 1...1))
        XCTAssertEqual(build.clicks[0][1].delay, 0.5, accuracy: 1e-9)
        XCTAssertEqual(build.clicks[1][0].style, "wipe"); XCTAssertEqual(build.clicks[1][0].direction, "bottom")
        XCTAssertEqual(build.clicks[1][0].target.paragraphs, 0...1)
        XCTAssertEqual(build.clicks[1][1].kind, .emphasis); XCTAssertEqual(build.clicks[1][1].style, "spin")
        XCTAssertEqual(build.clicks[1][1].delay, 0.25, accuracy: 1e-9); XCTAssertEqual(build.clicks[1][1].duration, 2, accuracy: 1e-9)
        XCTAssertTrue(warnings.isEmpty)
        let transition = try XCTUnwrap(PPTXAnimations.transition(root))
        XCTAssertEqual(transition.style, "push"); XCTAssertEqual(transition.direction, "top")
        XCTAssertEqual(transition.duration, 1.2, accuracy: 1e-9)
        let still = try XMLTree.read(Data("<p:sld xmlns:p=\"urn:p\"><p:cSld/></p:sld>".utf8), part: "s.xml")
        XCTAssertTrue(PPTXAnimations.build(still, warnings: &warnings).isEmpty); XCTAssertNil(PPTXAnimations.transition(still))
    }

    func testNotesMarkupRoundTripNeverLeaksTokens() {
        func visibleChars(_ spans: [NotesMarkupSpan]) -> [(Character, Bool, Bool)] {
            spans.flatMap { s in s.text.filter { $0 != "\n" }.map { ($0, s.bold, s.underline) } }
        }
        let samples = [
            "The __**bubble**__ went all the way back\nto Benny's __**house**__.\nAnd then do you know\n__** where **__ the\n__**bubble**__ went?",
            "先读**重点词**，再__划线__结束",
            "**bold**__underline__plain",
            "**multi\nline bold** plain"
        ]
        for raw in samples {
            let parsed = NotesMarkupCodec.parse(raw)
            XCTAssertFalse(parsed.map(\.text).joined().contains("**"))
            XCTAssertFalse(parsed.map(\.text).joined().contains("__"))
            let reencoded = NotesMarkupCodec.encode(parsed)
            let reparsed = NotesMarkupCodec.parse(reencoded)
            XCTAssertEqual(visibleChars(reparsed).map(\.0), visibleChars(parsed).map(\.0))
            XCTAssertEqual(visibleChars(reparsed).map(\.1), visibleChars(parsed).map(\.1))
            XCTAssertEqual(visibleChars(reparsed).map(\.2), visibleChars(parsed).map(\.2))
            XCTAssertEqual(NotesMarkupCodec.encode(reparsed), reencoded)
        }
        let compoundSpans = [
            NotesMarkupSpan(text: "ice", bold: true, underline: false),
            NotesMarkupSpan(text: " cream", bold: true, underline: true)
        ]
        let encoded = NotesMarkupCodec.encode(compoundSpans)
        XCTAssertEqual(encoded, "**ice__ cream**__")
        XCTAssertEqual(NotesMarkupCodec.parse(encoded), compoundSpans)
    }

    /// A small deck built in memory: a table, an animated group, custom geometry, a see-through colour and bullets.
    private func makeDeck(_ slide: String, rels: String = "") throws -> Data {
        let archive = try XCTUnwrap(Archive(accessMode: .create))
        func add(_ name: String, _ text: String) throws {
            let data = Data(text.utf8)
            try archive.addEntry(with: name, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate) { position, size in
                data.subdata(in: Int(position)..<Int(position) + size)
            }
        }
        try add("ppt/presentation.xml", """
        <p:presentation xmlns:p="urn:p" xmlns:r="urn:r"><p:sldIdLst><p:sldId id="256" r:id="rId1"/></p:sldIdLst><p:sldSz cx="12192000" cy="6858000"/></p:presentation>
        """)
        try add("ppt/_rels/presentation.xml.rels", """
        <Relationships><Relationship Id="rId1" Type="http://x/slide" Target="slides/slide1.xml"/></Relationships>
        """)
        try add("ppt/slides/slide1.xml", slide)
        if !rels.isEmpty { try add("ppt/slides/_rels/slide1.xml.rels", rels) }
        return try XCTUnwrap(archive.data)
    }

    func testTablesGroupsCustomGeometryAlphaAndBullets() throws {
        let slide = """
        <p:sld xmlns:p="urn:p" xmlns:a="urn:a"><p:cSld><p:spTree>
        <p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="10" name="Table"/></p:nvGraphicFramePr>
          <p:xfrm><a:off x="0" y="0"/><a:ext cx="2000" cy="1000"/></p:xfrm>
          <a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/table"><a:tbl>
            <a:tblPr firstRow="1" bandRow="1"/>
            <a:tblGrid><a:gridCol w="1000"/><a:gridCol w="1000"/></a:tblGrid>
            <a:tr h="500"><a:tc gridSpan="2"><a:txBody><a:p><a:r><a:t>Head</a:t></a:r></a:p></a:txBody><a:tcPr/></a:tc><a:tc hMerge="1"><a:txBody><a:p/></a:txBody></a:tc></a:tr>
            <a:tr h="500"><a:tc><a:txBody><a:p><a:r><a:t>A</a:t></a:r></a:p></a:txBody><a:tcPr><a:solidFill><a:srgbClr val="FF0000"/></a:solidFill></a:tcPr></a:tc>
              <a:tc><a:txBody><a:p><a:r><a:t>B</a:t></a:r></a:p></a:txBody><a:tcPr><a:lnB w="12700"><a:solidFill><a:srgbClr val="000000"/></a:solidFill></a:lnB></a:tcPr></a:tc></a:tr>
          </a:tbl></a:graphicData></a:graphic></p:graphicFrame>
        <p:grpSp><p:nvGrpSpPr><p:cNvPr id="20" name="Group"/></p:nvGrpSpPr>
          <p:grpSpPr><a:xfrm rot="5400000"><a:off x="1000" y="1000"/><a:ext cx="1000" cy="1000"/><a:chOff x="0" y="0"/><a:chExt cx="2000" cy="2000"/></a:xfrm></p:grpSpPr>
          <p:sp><p:nvSpPr><p:cNvPr id="21" name="Free"/></p:nvSpPr><p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="2000" cy="1000"/></a:xfrm>
            <a:custGeom><a:pathLst><a:path w="100" h="100"><a:moveTo><a:pt x="0" y="0"/></a:moveTo><a:lnTo><a:pt x="100" y="0"/></a:lnTo><a:lnTo><a:pt x="50" y="100"/></a:lnTo><a:close/></a:path></a:pathLst></a:custGeom>
            <a:solidFill><a:srgbClr val="00FF00"><a:alpha val="50000"/></a:srgbClr></a:solidFill></p:spPr></p:sp>
          <p:sp><p:nvSpPr><p:cNvPr id="22" name="List"/></p:nvSpPr><p:spPr><a:xfrm><a:off x="0" y="1000"/><a:ext cx="2000" cy="1000"/></a:xfrm></p:spPr>
            <p:txBody><a:bodyPr/><a:p><a:pPr marL="342900" indent="-342900"><a:buFont typeface="Wingdings"/><a:buChar char="&#xF0D8;"/></a:pPr><a:r><a:t>Point</a:t></a:r></a:p>
            <a:p><a:pPr><a:buAutoNum type="alphaLcParenR"/></a:pPr><a:r><a:t>one</a:t></a:r></a:p><a:p><a:pPr><a:buAutoNum type="alphaLcParenR"/></a:pPr><a:r><a:t>two</a:t></a:r></a:p></p:txBody></p:sp>
        </p:grpSp>
        </p:spTree></p:cSld>
        <p:timing><p:tnLst><p:par><p:cTn id="1" nodeType="tmRoot"><p:childTnLst><p:seq><p:cTn id="2" nodeType="mainSeq"><p:childTnLst>
          <p:par><p:cTn id="3"><p:stCondLst><p:cond delay="indefinite"/></p:stCondLst><p:childTnLst><p:par><p:cTn id="4"><p:childTnLst>
            <p:par><p:cTn id="5" presetID="6" presetClass="entr" presetSubtype="32"><p:childTnLst><p:animEffect filter="circle(out)"><p:cBhvr><p:cTn id="6" dur="500"/><p:tgtEl><p:spTgt spid="20"/></p:tgtEl></p:cBhvr></p:animEffect></p:childTnLst></p:cTn></p:par>
            <p:par><p:cTn id="7" presetID="42" presetClass="path"><p:childTnLst><p:animMotion path="M 0 0 L 0.25 0 L 0.25 0.5 E"><p:cBhvr><p:cTn id="8" dur="2000"/><p:tgtEl><p:spTgt spid="10"/></p:tgtEl></p:cBhvr></p:animMotion></p:childTnLst></p:cTn></p:par>
            <p:par><p:cTn id="9" presetID="6" presetClass="emph"><p:childTnLst><p:animScale><p:cBhvr><p:cTn id="10" dur="500" autoRev="1"/><p:tgtEl><p:spTgt spid="10"/></p:tgtEl></p:cBhvr><p:by x="150000" y="150000"/></p:animScale></p:childTnLst></p:cTn></p:par>
          </p:childTnLst></p:cTn></p:par></p:childTnLst></p:cTn></p:par>
        </p:childTnLst></p:cTn></p:seq></p:childTnLst></p:cTn></p:par></p:tnLst></p:timing>
        <p:transition><p:fade thruBlk="1"/></p:transition></p:sld>
        """
        let deck = try PPTXReader.read(makeDeck(slide))
        let page = try XCTUnwrap(deck.slides.first)
        // Table: the header spans both columns, three cells with text, a red cell and a bottom line under B.
        let texts = page.elements.compactMap { e -> (SlideRect, String)? in
            if case .text(let r, let list, _) = e { return (r, list.flatMap(\.runs).map(\.text).joined()) } else { return nil }
        }
        let head = try XCTUnwrap(texts.first { $0.1 == "Head" })
        XCTAssertEqual(head.0.width, 2000, accuracy: 0.5)
        let red = try XCTUnwrap(page.elements.indices.first { if case .text(_, let l, _) = page.elements[$0] { return l.first?.runs.first?.text == "A" } else { return false } })
        XCTAssertEqual(page.styles[red]?.fill, "FF0000")
        XCTAssertTrue(page.styles.values.contains { $0.kind == "line" && $0.line == "000000" })
        XCTAssertTrue(page.owners[red].contains(10))
        // Group: children carry the group's id; its 90° turn reaches them; custom geometry and see-through fill.
        let free = try XCTUnwrap(page.elementIDs.firstIndex(of: 21))
        XCTAssertEqual(page.owners[free], [20])
        XCTAssertEqual(page.styles[free]?.kind, "custom")
        XCTAssertEqual(page.styles[free]?.paths.first?.commands.count, 4)
        XCTAssertEqual(page.styles[free]?.fill, "00FF0080")
        XCTAssertEqual(page.styles[free]?.rotation ?? 0, 90, accuracy: 1e-9)
        // Bullets: a Wingdings arrow becomes a Unicode arrow; auto-numbering counts on.
        let list = try XCTUnwrap(page.elementIDs.firstIndex(of: 22))
        guard case .text(_, let paragraphs, _) = page.elements[list] else { return XCTFail("list is text") }
        XCTAssertEqual(paragraphs.map { $0.bullet?.text }, ["➢", "a)", "b)"])
        XCTAssertEqual(paragraphs[0].indent, -342900)
        // Animations: the group's effect and the table's path and grow survive (they target groups / frames).
        XCTAssertEqual(page.build.clicks.count, 1)
        XCTAssertEqual(page.build.clicks[0].map(\.style), ["iris", "path", "grow"])
        XCTAssertEqual(page.build.clicks[0][0].direction, "out")
        XCTAssertEqual(page.build.clicks[0][1].motion.last?.y ?? 0, 0.5, accuracy: 1e-9)
        XCTAssertEqual(page.build.clicks[0][2].scaleX, 1.5, accuracy: 1e-9)
        XCTAssertTrue(page.build.clicks[0][2].autoReverse)
        XCTAssertEqual(page.transition?.style, "fadeBlack")
        XCTAssertTrue(page.warnings.isEmpty, page.warnings.joined())
    }

    func testHelpersNumberingSymbolsFontsAndMotion() {
        XCTAssertEqual(PPTXReader.numberLabel(4, scheme: "romanUcPeriod"), "IV.")
        XCTAssertEqual(PPTXReader.numberLabel(28, scheme: "alphaLcParenBoth"), "(ab)")
        XCTAssertEqual(PPTXReader.numberLabel(3, scheme: "circleNumDbPlain"), "③")
        XCTAssertEqual(PPTXReader.numberLabel(12, scheme: "ea1ChsPeriod"), "十二、")
        XCTAssertEqual(PPTXReader.bulletCharacter("\u{F0FC}", font: "Wingdings"), "✔")
        XCTAssertEqual(PPTXReader.bulletCharacter("\u{F0B7}", font: "Symbol"), "•")
        // An embedded font: an EOT header with "LP" magic around plain TrueType data comes out unwrapped.
        var eot = [UInt8](repeating: 0, count: 82)
        let font: [UInt8] = [0, 1, 0, 0] + [UInt8](repeating: 7, count: 12)
        let total = UInt32(eot.count + font.count), size = UInt32(font.count)
        for i in 0..<4 { eot[i] = UInt8((total >> (8 * UInt32(i))) & 255); eot[4 + i] = UInt8((size >> (8 * UInt32(i))) & 255) }
        eot[34] = 0x4C; eot[35] = 0x50
        XCTAssertEqual(PPTXReader.unwrapEOT(Data(eot + font)), Data(font))
        eot[12] = 4 // MicroType compressed: not supported, skipped
        XCTAssertNil(PPTXReader.unwrapEOT(Data(eot + font)))
        let path = PPTXAnimations.motionPath("M 0.1 0.1 L 0.2 0.1 C 0.3 0.1 0.3 0.3 0.2 0.3 Z E")
        XCTAssertEqual(path.first, SlidePoint(x: 0, y: 0))
        XCTAssertEqual(path.last, SlidePoint(x: 0, y: 0))
        XCTAssertEqual(path.count, 15)
        // Nested group placement: a child of a group rotated 90° about its centre moves with it.
        var place = PPTXReader.GroupPlacement()
        let transform = try! XMLTree.read(Data(#"<a:xfrm xmlns:a="urn:a" rot="5400000"><a:off x="0" y="0"/><a:ext cx="200" cy="100"/></a:xfrm>"#.utf8), part: "x")
        place = place.entering(transform)
        let placed = place.place(SlideRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertEqual(placed.rotation, 90, accuracy: 1e-9)
        XCTAssertEqual(placed.rect.x + placed.rect.width / 2, 100, accuracy: 1e-6)
        XCTAssertEqual(placed.rect.y + placed.rect.height / 2, 0, accuracy: 1e-6)
    }
}
