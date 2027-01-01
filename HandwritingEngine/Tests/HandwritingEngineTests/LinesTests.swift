import Foundation
import Testing
@testable import HandwritingEngine

private let title = LineStyle(isTitle: true), middle = LineStyle(alignment: .middle)
private func easy() throws -> Hand {
    try JSONDecoder().decode(Hand.self, from: Data(contentsOf: URL(filePath: #filePath).appending(path: "../../../../Hands/easy.json").standardized))
}

@Test func stylesStayWithTheirLines() {
    var page = StyledText("Camping\nTent\nTorch", styles: [title, .plain, middle])
    page.setText("Camping\n\nTent\nTorch")
    #expect(page.styles == [title, .plain, .plain, middle])
    page.setText("Camping list\n\nTent\nTorch")
    #expect(page.styles == [title, .plain, .plain, middle])
    page.setText("Camping list\n\nTent\nTorch\n")
    #expect(page.styles == [title, .plain, .plain, middle, middle])
    page.setText("New\nCamping list\n\nTent\nTorch\n")
    #expect(page.style(of: 1) == title && page.style(of: 4) == middle && page.style(of: 0) == .plain)
    page.setText("")
    #expect(page.styles.isEmpty)
    // Return in and after a title.
    page = StyledText("Camping list", styles: [title])
    page.setText("Camping\n list")
    #expect(page.styles == [title])
    page = StyledText("Camping list", styles: [title])
    page.setText("\nCamping list")
    #expect(page.styles == [.plain, title])
}

@Test func returnGoesOnWithAList() {
    var page = StyledText("• Tent")
    #expect(page.insertReturn(at: 6..<6) == 9)
    #expect(page.text == "• Tent\n• ")
    #expect(page.insertReturn(at: 9..<9) == 7)
    #expect(page.text == "• Tent\n")
    #expect(page.insertReturn(at: 7..<7) == nil)
    page = StyledText("1. One\n2. Two\n3. Three\n\n7. Seven")
    #expect(page.insertReturn(at: 6..<6) == 10)
    #expect(page.text == "1. One\n2. \n3. Two\n4. Three\n\n7. Seven")
    // Before the number, Return only makes room.
    #expect(page.insertReturn(at: 0..<0) == nil)
    page = StyledText("9) Nine")
    #expect(page.insertReturn(at: 7..<7) == 12)
    #expect(page.text == "9) Nine\n10) ")
    page = StyledText("Plain 3. text")
    #expect(page.insertReturn(at: 13..<13) == nil)
}

@Test func linesBecomeListsAndTitles() {
    var page = StyledText("Tent\nTorch\n\nJacket")
    var chosen = page.set(.bullets, on: 0..<18)
    #expect(page.text == "• Tent\n• Torch\n\n• Jacket" && chosen == 2..<24)
    chosen = page.set(.numbers, on: chosen)
    #expect(page.text == "1. Tent\n2. Torch\n\n3. Jacket")
    #expect((0...3).map(page.kind) == [.numbers, .numbers, .text, .numbers])
    chosen = page.set(.title, on: 4..<4)
    #expect(page.text == "Tent\n2. Torch\n\n3. Jacket" && chosen == 1..<1 && page.kind(of: 0) == .title)
    chosen = page.set(.text, on: chosen)
    #expect(page.kind(of: 0) == .text && page.styles.isEmpty)
    page.set(.right, on: 0..<0)
    #expect(page.styles == [LineStyle(alignment: .right)])
    // On an empty page.
    page = StyledText("")
    #expect(page.set(.bullets, on: 0..<0) == 2..<2)
    #expect(page.text == "• ")
    #expect(page.set(.text, on: 2..<2) == 0..<0)
    // The next number follows the line above.
    page = StyledText("1. One\nTwo")
    #expect(page.set(.numbers, on: 10..<10) == 13..<13)
    #expect(page.text == "1. One\n2. Two")
}

@Test func plainTextIsWrittenAsBefore() throws {
    let text = "One two three\n\nFour five", hand = try easy()
    #expect(Composer().compose([.text(text)], in: hand, seed: 3) == Composer().compose([.text(text, styles: [.plain, .plain])], in: hand, seed: 3))
}

@Test func titlesAndAlignmentMoveTheWriting() throws {
    let hand = try easy(), style = PageStyle(margin: 100, largestXHeight: 30, smallestXHeight: 30, neatness: 1)
    func page(_ style2: LineStyle) -> Page { Composer(style: style).compose([.text("Camping list", styles: [style2])], in: hand, seed: 2) }
    func box(_ page: Page) -> CGRect { page.wordBoxes.map(\.frame).reduce(page.wordBoxes[0].frame) { $0.union($1) } }
    let plain = page(.plain), big = page(title)
    #expect(box(big).width > box(plain).width * 1.2)
    #expect(big.strokes.filter { $0.word == PlacedStroke.noWord }.count == 1)
    #expect(abs(box(page(middle)).midX - 500) < 15)
    #expect(abs(box(page(LineStyle(alignment: .right))).maxX - 900) < 15)
    #expect(big.words == ["Camping", "list"])
}

@Test func aListHangsFromItsDots() throws {
    let hand = try easy(), style = PageStyle(margin: 100, largestXHeight: 34, smallestXHeight: 34, neatness: 1)
    let page = Composer(style: style).compose("• Two warm sleeping bags and a tent with all of its pegs for the night\n• Torch", in: hand, seed: 2)
    let boxes = page.wordBoxes
    #expect(page.missing.isEmpty)
    #expect(page.words.first == "•" && Set(boxes.map(\.row)).count >= 3)
    let firstWord = boxes[1].frame.minX
    #expect(boxes[0].frame.maxX < firstWord)
    for row in Set(boxes.map(\.row)) {
        let words = boxes.filter { $0.row == row && $0.frame.width > 20 }
        #expect(abs(words[0].frame.minX - firstWord) < 14)
    }
}

@Test func everybodyGetsTheirOwnName() {
    #expect(Greeting.name(in: "\nDear Alex,\n\nThank you") == "Alex")
    #expect(Greeting.name(in: "Hi Tom and Mae!") == "Tom and Mae")
    #expect(Greeting.name(in: "Milk, eggs") == nil && Greeting.name(in: "") == nil && Greeting.name(in: "Dearly loved") == nil)
    #expect(Greeting.replace("Al", with: "Mia", in: "Dear Al,\nAlso, Al's boat. Al") == "Dear Mia,\nAlso, Mia's boat. Mia")
    #expect(Greeting.replace("Al", with: "Al B", in: "Al Al") == "Al B Al B")
    #expect(Greeting.names(in: "Alex\n  Margaret \n\n3. Oliver,\n• Uncle Ben") == ["Alex", "Margaret", "Oliver", "Uncle Ben"])
    #expect(Greeting.names(in: "Alex, Margaret; Sofia and Mark") == ["Alex", "Margaret", "Sofia and Mark"])
    #expect(Greeting.names(in: " \n") == [])
}

@Test func typedLinesAndLettersCanBeFoundOnThePage() {
    let glyph = Glyph(strokes: [[InkPoint(x: 0, y: -1, t: 0), InkPoint(x: 0.5, y: 0, t: 0.1)]])
    let hand = Hand(glyphs: ["a": [glyph], "b": [glyph]])
    let style = PageStyle(largestXHeight: 25, smallestXHeight: 25)
    let text = "ab a\n\n" + Array(repeating: "abab", count: 40).joined(separator: " ") + "\n"
    let page = Composer(style: style).compose(text, in: hand)
    #expect(page.lines.map(\.words) == [0..<2, 2..<2, 2..<42, 42..<42])
    #expect(page.lines.first?.rows == 0..<1 && page.lines.last?.rows.upperBound == page.baselines.count)
    #expect(zip(page.lines, page.lines.dropFirst()).allSatisfy { $0.rows.upperBound == $1.rows.lowerBound })
    for (index, word) in page.words.enumerated() {
        let stops = page.stops[index] ?? []
        #expect(stops.count == word.count + 1 && stops == stops.sorted())
    }
    // Typing more never moves what is there.
    let longer = Composer(style: style).compose(text + "ab ba", in: hand)
    #expect(Array(longer.strokes.prefix(page.strokes.count)) == page.strokes)
}
