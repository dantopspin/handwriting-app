import Foundation
import Testing
@testable import HandwritingEngine

private func easy() throws -> Hand {
    try JSONDecoder().decode(Hand.self, from: Data(contentsOf: URL(filePath: #filePath).appending(path: "../../../../Hands/easy.json").standardized))
}
private func style(_ height: Double, ruled: Bool = false) -> PageStyle {
    var style = PageStyle(margin: 96, largestXHeight: 26, smallestXHeight: 26, lineHeight: 3.6, emptyLine: ruled ? 1 : 0.75)
    (style.sheetHeight, style.footroom) = (height, 98)
    return style
}
private func ys(_ page: Page, _ row: Int) -> [Double] { page.strokes.filter { $0.row == row }.flatMap { $0.points.map(\.y) } }
private let long = Array(repeating: "We saw the lake, the old mill and the little bakery.", count: 14).joined(separator: "\n")

@Test(arguments: [434.0, 1000, 1294, 1414], [false, true]) func nothingStandsBetweenTwoSheets(height: Double, ruled: Bool) throws {
    let table = Table(rows: (1...20).map { ["Day \($0)", "We went for a walk"] })
    let page = Composer(style: style(height, ruled: ruled)).compose([.text(long), .table(table), .formula(Formula(typed: "x^2 + 1/2 = 3")), .text("The end")], in: try easy())
    #expect(page.sheets.count > 2)
    #expect(page.sheets.first?.rows.lowerBound == 0 && page.sheets.last?.rows.upperBound == page.baselines.count)
    for (one, next) in zip(page.sheets, page.sheets.dropFirst()) { #expect(one.rows.upperBound == next.rows.lowerBound && abs(next.top - one.top - height - 28) < 0.001) }
    let foot = page.sheets.last!.top + height
    #expect(abs(Double(page.size.height) - foot) < 0.001, "\(page.size.height) \(foot)")
    #expect(page.sizes.count == page.baselines.count)
    for sheet in page.sheets {
        let strokes = page.strokes.filter { sheet.rows.contains($0.row) }
        let ys: [Double] = strokes.flatMap { $0.points.map(\.y) }
        #expect((ys.min() ?? sheet.top) >= sheet.top && (ys.max() ?? sheet.top) <= sheet.top + height)
    }
}

@Test func aNewPageBeginsWhereItWasAsked() throws {
    var text = StyledText("One\nTwo\nThree")
    #expect(text.startPage(at: 3) == 4)
    #expect(text.text == "One\n\nTwo\nThree" && text.style(of: 1).startsPage)
    let page = Composer(style: style(1294)).compose([.text(text.text, styles: text.styles)], in: try easy())
    #expect(page.sheets.map(\.rows) == [0..<1, 1..<4])
    // At the start of a line nothing is added.
    var other = StyledText("One\nTwo")
    #expect(other.startPage(at: 4) == 4 && other.text == "One\nTwo" && other.style(of: 1).startsPage)
    // Typing and Return do not make more sheets, and deleting the line takes the sheet away.
    other.setText("One\nTwo more\nAnd more")
    #expect(other.styles.filter(\.startsPage).count == 1)
    other.setText("OneTwo more\nAnd more")
    #expect(other.styles.filter(\.startsPage).isEmpty)
    // A break before a table leaves no empty line above it.
    let table = Table(rows: [["a", "b"]]), broken = [LineStyle.plain, LineStyle(startsPage: true)]
    let pages = Composer(style: style(1294)).compose([.text("One\n", styles: broken), .table(table)], in: try easy())
    #expect(pages.sheets.count == 2 && pages.baselines[1] == pages.baselines[2])
}

@Test func largeAndSmallLettersKeepTheirRoom() throws {
    let hand = try easy(), text = "Happy days\nHappy days\nHappy days"
    for ruled in [false, true] {
        let plain = Composer(style: style(1294, ruled: ruled)).compose(text, in: hand)
        let sized = Composer(style: style(1294, ruled: ruled)).compose([.text(text, styles: [.plain, LineStyle(size: .large), LineStyle(size: .small)])], in: hand)
        func height(_ page: Page, _ row: Int) -> Double { let ys = ys(page, row); return ys.max()! - ys.min()! }
        #expect(height(sized, 1) > 1.3 * height(plain, 1) && height(sized, 2) < 0.85 * height(plain, 2))
        #expect(sized.baselines[1] > plain.baselines[1])
        for row in 0..<2 {
            let above = ys(sized, row).max()!, below = ys(sized, row + 1).min()!
            #expect(above < below + 0.3 * sized.xHeight)
        }
        // Printed lines stay under the writing.
        if ruled { #expect(sized.baselines.allSatisfy { let lines = ($0 - sized.baselines[0]) / sized.lineSpacing; return abs(lines - lines.rounded()) < 0.001 }) }
    }
}

@Test func aWordHasOneInk() throws {
    var marks: [Mark] = []
    marks.toggle(.ink("red"), on: 1...2)
    marks.toggle(.ink("blue"), on: 2...2)
    #expect(marks.ink(on: 1...1) == "red" && marks.ink(on: 2...2) == "blue" && marks.ink(on: 1...2) == nil && marks.ink(on: 0...0) == nil)
    let hand = try easy(); let plain = Composer().compose("one two three", in: hand), colored = Composer().compose("one two three", in: hand, marks: marks)
    #expect(plain.strokes.map(\.points) == colored.strokes.map(\.points))
    #expect(colored.strokes.allSatisfy { $0.ink == [nil, "red", "blue"][$0.word] })
    marks.toggle(.ink("blue"), on: 2...2)
    #expect(marks.ink(on: 2...2) == nil)
    let saved = try JSONDecoder().decode([Mark].self, from: JSONEncoder().encode(marks))
    #expect(saved == marks)
}

@Test func olderPagesStillOpen() throws {
    let old = Data(#"[{"isTitle":true,"alignment":"middle"}]"#.utf8)
    let styles = try JSONDecoder().decode([LineStyle].self, from: old)
    #expect(styles == [LineStyle(isTitle: true, alignment: .middle)])
}

@Test func aNameDoesNotGetASheetOfItsOwn() throws {
    let hand = try easy()
    var tight = style(1294)
    tight.tightFootroom = 87
    var saved = 0
    for count in 6...30 {
        let text = "Dear Margaret,\n" + Array(repeating: "Hello there.", count: count).joined(separator: "\n") + "\n\nWith love,\nSam"
        let plain = Composer(style: style(1294)).compose(text, in: hand), close = Composer(style: tight).compose(text, in: hand)
        #expect(close.sheets.count <= plain.sheets.count && close.words == plain.words && close.baselines.count == plain.baselines.count)
        if close.sheets.count == plain.sheets.count { #expect(close.baselines == plain.baselines); continue }
        saved += 1
        #expect(close.strokes.allSatisfy { $0.points.allSatisfy { point in close.sheets.contains { point.y > $0.top && point.y < $0.top + $0.height - 40 } } })
        for (one, next) in zip(close.baselines, close.baselines.dropFirst()) { #expect(next - one > 0.6 * 0.87 * 3.6 * 26) }
    }
    #expect(saved >= 2)
    // A page somebody asked for stays.
    #expect(Composer(style: tight).compose([.text("One\nTwo", styles: [.plain, LineStyle(startsPage: true)])], in: hand).sheets.count == 2)
}
