import HandwritingEngine
import Testing
@testable import Escritoire

@Test func theWritingStaysOffWhatIsPrinted() {
    for paper in Paper.all {
        let usual = paper.style()
        for writing in WritingSize.allCases {
            for lines in Spread.allCases {
                for margins in Spread.allCases {
                    let style = paper.style(Fit(writing: writing, lines: lines, margins: margins))
                    // Nothing is printed along the sides of a paper with rows at its head and foot.
                    if paper.pattern?.place != .rows { #expect(style.margin > paper.edge + 30, "\(paper.name)") }
                    #expect(style.width - style.left - style.margin > 450, "\(paper.name)")
                    if paper.ruling != nil { #expect(style.lineHeight == usual.lineHeight, "\(paper.name)") }
                    if usual.indent > 0 { #expect(style.left == usual.left, "\(paper.name)") }
                }
            }
        }
    }
}

@MainActor @Test func goingBackBringsTheFitBack() {
    let letter = Letter(occasion: .everyday, hand: .easy, handVersion: "", text: "Hello")
    let before = letter.version, style = letter.style
    letter.fit.slant = 0.2
    #expect(letter.version.differsOnlyOnSlider(from: before))
    letter.fit.lines = .more
    #expect(!letter.version.differsOnlyOnSlider(from: before))
    #expect(letter.style != style)
    letter.version = before
    #expect(letter.style == style && letter.fit == Fit())
    // Nobody chose a size, so a long file still may.
    #expect(letter.writingName.isEmpty)
}
