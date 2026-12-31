import Foundation
import Testing
@testable import HandwritingEngine

private func realHand(_ name: String) throws -> Hand {
    let folder = URL(filePath: #filePath).appending(path: "../../../../Hands").standardized
    return try JSONDecoder().decode(Hand.self, from: Data(contentsOf: folder.appending(path: "\(name).json")))
}

private let launchHands = ["easy", "flowing", "narrow", "quick", "slender", "small", "tidy", "upright"]
private let style = PageStyle(width: 1000, margin: 70, largestXHeight: 27, smallestXHeight: 27, lineHeight: 3.5, minimumHeight: 200, emptyLine: 1, neatness: 0.6)

private func right(_ page: Page) -> Double { page.strokes.flatMap(\.points).map(\.x).max() ?? 0 }

@Test func marksNeverMoveTheWriting() throws {
    let hand = try realHand("easy"), text = "One two three four five six seven eight nine ten eleven twelve"
    let plain = Composer(style: style).compose(text, in: hand, seed: 4)
    let marked = Composer(style: style).compose(text, in: hand, marks: [Mark(.underline, words: 1...7), Mark(.bold, words: 2...3), Mark(.highlight(.mint), words: 0...9)], seed: 4)
    let words = marked.strokes.filter { $0.word != PlacedStroke.noWord }
    #expect(words.map(\.points) == plain.strokes.map(\.points))
    #expect(Set(words.filter { $0.weight > 1 }.map(\.word)) == [2, 3])
}

@Test func aMarkGetsOnePieceOnEveryLine() throws {
    let page = Composer(style: style).compose("One two three four five six seven eight nine ten eleven twelve", in: try realHand("easy"),
                                              marks: [Mark(.underline, words: 0...11), Mark(.highlight(.sun), words: 0...11)], seed: 4)
    let rows = Set(page.strokes.map(\.row))
    #expect(rows.count > 1)
    #expect(page.highlights.map(\.row).sorted() == rows.sorted())
    #expect(page.strokes.filter { $0.word == PlacedStroke.noWord }.map(\.row).sorted() == rows.sorted())
    // Highlighting comes when the ink is dry.
    #expect(page.highlights[0].start > page.strokes.last!.end)
    #expect(page.duration == page.highlights.last!.end)
}

@Test func typedFormulasAreUnderstood() {
    #expect(Formula(typed: "x^2 + 1") == .row([.power(.text("x"), .text("2")), .text("+1")]))
    #expect(Formula(typed: "x²") == .power(.text("x"), .text("2")))
    #expect(Formula(typed: "1/2") == .fraction(.text("1"), .text("2")))
    #expect(Formula(typed: "a + 2x/3") == .row([.text("a+"), .fraction(.text("2x"), .text("3"))]))
    #expect(Formula(typed: "(a+b)/(2c)") == .fraction(.text("a+b"), .text("2c")))
    #expect(Formula(typed: "√(x+1)") == .root(.text("x+1")))
    #expect(Formula(typed: "x_1") == .index(.text("x"), .text("1")))
    #expect(Formula(typed: "3.14 * 2") == .text("3.14×2"))
    #expect(Formula(typed: "e^(-x)") == .power(.text("e"), .text("−x")))
}

@Test(arguments: ["", "(", ")", "^", "/", "√", "x^", "1/", "((x)", "x)y", "_", "-", "a//b", "^^2", "√√", "x^-", ")))(((", "½²"])
func unfinishedFormulasDoNotFail(_ text: String) throws {
    let formula = Formula(typed: text)
    _ = Composer(style: style).compose([.text("a"), .formula(formula), .text("b")], in: try realHand("easy"))
}

@Test(arguments: launchHands)
func everyHandWritesEverySign(_ name: String) throws {
    let hand = try realHand(name)
    for sign in "×÷±−·≤≥≠≈°√π∞∫Σ→αβγδεθλμσφωΔΩ½¼¾²³₂⁻" {
        let versions = hand.versions(of: sign)
        #expect(!versions.isEmpty, "\(sign)")
        for glyph in versions {
            #expect(glyph.maxX - glyph.minX < 2.7 && glyph.top > -2.6 && glyph.bottom < 1.2, "\(sign) \(glyph.minX) \(glyph.maxX) \(glyph.top) \(glyph.bottom)")
        }
    }
}

@Test(arguments: launchHands)
func longFormulasAndWideTablesStayOnThePage(_ name: String) throws {
    let hand = try realHand(name)
    let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    let page = Composer(style: style).compose([
        .formula(Formula(typed: "(a+b+c+d+e+f+g+h+i+j+k+l+m+n+o+p+q+r+s)/(2abcdefgh) = √(1+2+3+4+5+6+7+8+9+10+11+12+13+14+15)")),
        .table(Table(rows: [days, days])),
    ], in: hand, seed: 2)
    #expect(right(page) < 1000 - 70 + 0.7 * 27)
    #expect(page.missing.isEmpty)
}

@Test func tallFormulasStayClearOfTheirNeighbours() throws {
    let page = Composer(style: style).compose([.text("agility"), .formula(Formula(typed: "x = (1/2 + 3/4)/(5/6 + 7/8)")), .text("Kind")], in: try realHand("easy"), seed: 1)
    func ys(_ rows: (Int) -> Bool) -> [Double] { page.strokes.filter { rows($0.row) }.flatMap(\.points).map(\.y) }
    #expect(ys { $0 == 0 }.max()! < ys { $0 == 1 }.min()!)
    #expect(ys { $0 == 1 }.max()! < ys { $0 == 2 }.min()!)
    // Ruled paper: the text below is still on a printed line.
    let lines = (page.baselines[2] - page.baselines[0]) / page.lineSpacing
    #expect(abs(lines - lines.rounded()) < 0.001)
}

@Test func wordsStayInsideTheirCells() throws {
    let page = Composer(style: style).compose([.table(Table(rows: [["Day", "Homework"], ["Monday", "Page 48, questions 1 to 6 and the long essay about rivers"]]))], in: try realHand("easy"), seed: 1)
    let middle = page.strokes.filter { stroke in
        let xs = stroke.points.map(\.x), ys = stroke.points.map(\.y)
        return stroke.word == PlacedStroke.noWord && ys.max()! - ys.min()! > 3 * (xs.max()! - xs.min()!)
    }.sorted { $0.points[0].x < $1.points[0].x }[1]
    for stroke in page.strokes where stroke.word >= 0 {
        let isLeft = [0, 2].contains(stroke.word)
        #expect(stroke.points.allSatisfy { isLeft ? $0.x < middle.points.map(\.x).min()! : $0.x > middle.points.map(\.x).max()! })
    }
    #expect(page.blocks == [0..<page.baselines.count])
}

@Test func emptyTablesAndMarksAreHarmless() throws {
    let hand = try realHand("easy")
    _ = Composer(style: style).compose([.table(Table(rows: [])), .table(Table(rows: [[]])), .table(Table(rows: [["", ""], []]))], in: hand)
    let page = Composer(style: style).compose("Hi", in: hand, marks: [Mark(.underline, words: 5...9), Mark(.highlight(.sky), words: 3...4)])
    #expect(page.highlights.isEmpty)
}

@Test func strokesAreInOrderOfTime() throws {
    let page = Composer(style: style).compose([.text("A list"), .table(Table(rows: [["a", "b"], ["c", "d"]])), .formula(Formula(typed: "a/b = 2"))],
                                              in: try realHand("easy"), marks: [Mark(.underline, words: 0...3)])
    #expect(zip(page.strokes, page.strokes.dropFirst()).allSatisfy { $0.end <= $1.start })
}

@Test func numbersInSumsAreNotJudged() {
    #expect(CheckedWriter.partsOfSums(["Example:", "4x", "−", "6", "=", "0", "today"]) == [1, 3, 5])
    #expect(CheckedWriter.partsOfSums(["Speed", "=", "distance", "/", "time"]) == [])
}
