import Foundation
import Testing
@testable import HandwritingEngine

@Test func marksAreAddedAndTakenAway() {
    var marks: [Mark] = []
    marks.toggle(.underline, on: 2...4)
    #expect(marks == [Mark(.underline, words: 2...4)])
    marks.toggle(.underline, on: 4...6)
    #expect(marks == [Mark(.underline, words: 2...6)])
    marks.toggle(.underline, on: 3...3)
    #expect(marks == [Mark(.underline, words: 2...2), Mark(.underline, words: 4...6)])
    marks.toggle(.underline, on: 2...2)
    marks.toggle(.underline, on: 4...6)
    #expect(marks.isEmpty)
}

@Test func aWordHasOneHighlighterColor() {
    var marks: [Mark] = []
    marks.toggle(.highlight(.sun), on: 0...5)
    marks.toggle(.bold, on: 1...1)
    marks.toggle(.highlight(.rose), on: 2...3)
    #expect(marks.highlighter(on: 2...3) == .rose)
    #expect(marks.highlighter(on: 0...1) == .sun)
    #expect(marks.highlighter(on: 0...5) == nil)
    marks.toggle(.highlight(.rose), on: 2...3)
    #expect(marks.highlighter(on: 2...2) == nil)
    #expect(marks.cover(1...1, with: .bold))
}

@Test func marksFollowTheirWords() {
    func words(_ text: String) -> [String] { text.split(separator: " ").map(String.init) }
    let old = words("the green color comes from chlorophil every day")
    let marks = [Mark(.highlight(.mint), words: 5...5), Mark(.underline, words: 1...2)]
    // A word before it, a corrected spelling, and a word inside a mark.
    #expect(marks.moved(from: old, to: words("In spring the green color comes from chlorophil every day")) == [Mark(.underline, words: 3...4), Mark(.highlight(.mint), words: 7...7)])
    #expect(marks.moved(from: old, to: words("the green color comes from chlorophyll every day")) == [Mark(.underline, words: 1...2), Mark(.highlight(.mint), words: 5...5)])
    #expect(marks.moved(from: old, to: words("the green leaf color comes from chlorophil every day")) == [Mark(.underline, words: 1...3), Mark(.highlight(.mint), words: 6...6)])
    #expect(marks.moved(from: old, to: words("the comes from every day")) == [])
    #expect(marks.moved(from: old, to: []) == [])
}

@Test func everyWordHasABox() throws {
    let folder = URL(filePath: #filePath).appending(path: "../../../../Hands").standardized
    let hand = try JSONDecoder().decode(Hand.self, from: Data(contentsOf: folder.appending(path: "easy.json")))
    let page = Composer().compose("One two three four five six seven eight nine ten eleven twelve", in: hand, marks: [Mark(.underline, words: 0...11)], seed: 1)
    #expect(page.wordBoxes.map(\.word) == Array(0..<12))
    for (a, b) in zip(page.wordBoxes, page.wordBoxes.dropFirst()) where a.row == b.row { #expect(a.frame.maxX < b.frame.minX) }
}

@Test func theReadersOwnSpacesAreNotMistakes() {
    let words = ["Their", "Calvin", "cycle", "uses", "it"]
    #expect(CheckedWriter.misread(words, in: ["The", "ir", "Calvincycleuses", "it"]) == [])
    #expect(CheckedWriter.misread(words, in: ["The", "in", "Calvim", "cycle", "uses", "it"]) == [0, 1])
    #expect(CheckedWriter.misread(words, in: ["Their", "Calvingaleuses", "it"]) == [1, 2, 3])
}

@Test func wordsAreCrossedOutThroughTheMiddle() throws {
    let folder = URL(filePath: #filePath).appending(path: "../../../../Hands").standardized
    let hand = try JSONDecoder().decode(Hand.self, from: Data(contentsOf: folder.appending(path: "easy.json")))
    let text = "One two three four five six seven eight nine ten eleven twelve"
    let plain = Composer().compose(text, in: hand, seed: 1)
    let page = Composer().compose(text, in: hand, marks: [Mark(.crossOut, words: 2...2), Mark(.underline, words: 2...2)], seed: 1)
    // The writing stays where it was, and the word can still be found and tapped.
    #expect(page.strokes.filter { $0.word != PlacedStroke.noWord }.map(\.points) == plain.strokes.map(\.points))
    #expect(page.wordBoxes == plain.wordBoxes)
    let lines = page.strokes.filter { $0.word == PlacedStroke.noWord }, box = try #require(page.wordBoxes.first { $0.word == 2 })
    #expect(lines.count == 2)
    let through = lines.filter { line in line.points.allSatisfy { $0.y < page.baselines[box.row] && $0.y > page.baselines[box.row] - page.xHeight } }
    #expect(through.count == 1)
    #expect(through[0].points.first!.x < box.frame.minX && through[0].points.last!.x > box.frame.maxX)
}

@Test func crossingOutIsSavedWithThePage() throws {
    var marks = [Mark(.underline, words: 0...1)]
    marks.toggle(.crossOut, on: 1...2)
    #expect(try JSONDecoder().decode([Mark].self, from: JSONEncoder().encode(marks)) == marks)
    marks.toggle(.crossOut, on: 1...2)
    #expect(marks == [Mark(.underline, words: 0...1)])
}
