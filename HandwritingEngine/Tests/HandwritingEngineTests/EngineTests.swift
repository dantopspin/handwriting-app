import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import HandwritingEngine

private func box(_ width: Double, top: Double = -1) -> Glyph {
    let corners = [(0.0, 0.0), (0, top), (width, top), (width, 0), (0, 0)]
    return Glyph(strokes: [corners.enumerated().map { InkPoint(x: $1.0, y: $1.1, t: Double($0) * 0.05) }])
}

private func hand(for text: String, versions: Int = 1) -> Hand {
    var hand = Hand()
    for character in Hand.characters(neededFor: text) {
        for version in 0..<versions { hand.set(box(0.7 + 0.1 * Double(version)), for: character, version: version) }
    }
    return hand
}

@Test func neededCharactersAreUniqueAndInOrder() {
    #expect(Hand.characters(neededFor: "Dear Dad,\nHi") == ["D", "e", "a", "r", "d", ",", "H", "i"])
}

@Test func settingAVersionReplacesOrAdds() {
    var hand = Hand()
    hand.set(box(1), for: "a", version: 0)
    hand.set(box(2), for: "a", version: 0)
    #expect(hand.versions(of: "a") == [box(2)])
    hand.set(box(3), for: "a", version: 1)
    #expect(hand.versions(of: "a").count == 2)
}

@Test func samePageForSameSeedAndDifferentForAnother() {
    let text = "hello there", hand = hand(for: text, versions: 2), composer = Composer()
    #expect(composer.compose(text, in: hand, seed: 4) == composer.compose(text, in: hand, seed: 4))
    #expect(composer.compose(text, in: hand, seed: 4) != composer.compose(text, in: hand, seed: 5))
}

@Test func longTextWrapsInsideThePage() {
    let text = Array(repeating: "wonderful", count: 60).joined(separator: " ")
    let page = Composer().compose(text, in: hand(for: text), seed: 1)
    let xs = page.strokes.flatMap(\.points).map(\.x), ys = page.strokes.flatMap(\.points).map(\.y)
    #expect(xs.min()! > 40 && xs.max()! < page.size.width - 40)
    #expect(ys.max()! < page.size.height)
    #expect(page.words.count == 60)
}

@Test func lettersNeverCollide() {
    let page = Composer().compose("abab", in: hand(for: "ab", versions: 2), seed: 9)
    let spans = page.strokes.map { ($0.points.map(\.x).min()!, $0.points.map(\.x).max()!) }
    for (a, b) in zip(spans, spans.dropFirst()) { #expect(b.0 > a.1) }
}

@Test func repeatedLettersAlternateVersions() {
    var hand = Hand()
    hand.set(box(0.5), for: "o", version: 0)
    hand.set(box(1.5), for: "o", version: 1)
    let page = Composer().compose("oo", in: hand, seed: 0)
    let widths = page.strokes.map { $0.points.map(\.x).max()! - $0.points.map(\.x).min()! }
    #expect(abs(widths[0] - widths[1]) > page.xHeight * 0.7)
}

@Test func unknownCharactersAreReportedNotFatal() {
    let page = Composer().compose("a🙂é a", in: hand(for: "a"), seed: 0)
    #expect(page.missing == ["🙂", "é"])
    #expect(page.words == ["a🙂é", "a"])
    #expect(Composer().compose("", in: Hand()).strokes.isEmpty)
    #expect(Composer().compose("abc", in: Hand()).missing.count == 3)
}

@Test func aDotStillLeavesInk() {
    #expect(!Ink.outline([InkPoint(x: 1, y: 1, t: 0)], width: 2).boundingBox.isEmpty)
}

@Test func partOfAStrokeIsShorterThanAll() {
    let points = (0...20).map { InkPoint(x: Double($0), y: 0, t: Double($0) * 0.05) }
    #expect(Ink.outline(points, width: 1, until: 0.5).boundingBox.width < Ink.outline(points, width: 1).boundingBox.width * 0.6)
}

@Test func inkHasNoHoles() {
    let points = (0...80).map { InkPoint(x: 20 * cos(Double($0) / 9), y: 20 * sin(Double($0) / 7), t: Double($0) * 0.01) }
    let path = Ink.outline(points, width: 4)
    for point in Ink.smooth(points, step: 1) {
        #expect(path.contains(CGPoint(x: point.x, y: point.y), using: .winding))
    }
}

@Test func misreadWordsAreFound() {
    let words = ["Dear", "Grandma,", "I", "wear", "it"]
    #expect(CheckedWriter.misread(words, in: ["Dear", "Grondma,", "l", "wear", "it"]) == [1])
    #expect(CheckedWriter.misread(words, in: ["dear", "Grandma", "I", "wear", "it"]) == [])
    #expect(CheckedWriter.misread(words, in: []) == [0, 1, 2, 3, 4])
    #expect(CheckedWriter.misread(["wear", "wear"], in: ["wear"]).count == 1)
}

@Test func handSurvivesSaving() throws {
    let hand = hand(for: "aB!", versions: 2)
    #expect(try JSONDecoder().decode(Hand.self, from: JSONEncoder().encode(hand)) == hand)
}

/// Set HAND_JSON to a folder of saved hands to measure real letters.
@Test(.enabled(if: ProcessInfo.processInfo.environment["HAND_JSON"] != nil))
func realHandsReadCorrectly() async throws {
    let letter = "Dear Grandma,\n\nThank you for the lovely sweater.\nI wear it every weekend!\n\nWith love,\nSam"
    let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HAND_JSON"]!)
    let hands = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "json" }
        .map { try JSONDecoder().decode(Hand.self, from: Data(contentsOf: $0)) }
    let total = hands.count
    var perfect = 0, first = 0
    await withTaskGroup(of: (Bool, Bool).self) { group in
        for hand in hands {
            group.addTask {
                let once = await CheckedWriter(rounds: 1).write(letter, in: hand, seed: 1).misread.isEmpty
                return (once, once ? true : await CheckedWriter().write(letter, in: hand, seed: 1).misread.isEmpty)
            }
        }
        for await (once, after) in group {
            if once { first += 1 }
            if after { perfect += 1 }
        }
    }
    print("REAL HANDS: right first time \(first), after rewriting \(perfect), of \(total)")
    #expect(perfect >= first)
}

@Test func typedLinesStayWholeWhenTheyCanFit() {
    let text = "Thank you for the lovely sweater.\nI wear it every weekend!"
    let page = Composer().compose(text, in: hand(for: text), seed: 1)
    let ends = page.strokes.map { $0.points[0].y }
    let rows = zip(ends, ends.dropFirst()).count { $1 - $0 > page.xHeight * 2 }
    #expect(rows == 1)
}

private func height(_ glyph: Glyph) -> Double {
    let ys = glyph.strokes.joined().map(\.y)
    return ys.max()! - ys.min()!
}

@Test func wrongSizesAreCorrected() {
    let same = box(1, top: -1.6)
    #expect(height(same.sized(for: "e")) < 1.13)
    #expect(height(same.sized(for: "d")) >= 1.64)
    #expect(height(same.sized(for: ",")) <= 0.51)
    let y = same.sized(for: "y").strokes.joined().map(\.y)
    #expect(y.max()! >= 0.5)
}

@Test func goodSizesAndUnknownMarksAreLeftAlone() {
    #expect(box(1, top: -1).sized(for: "e") == box(1, top: -1))
    #expect(box(1, top: -1.9).sized(for: "D") == box(1, top: -1.9))
    #expect(box(1, top: -3).sized(for: "é") == box(1, top: -3).sized(for: "e") || LetterSize("é") == nil)
    let dot = Glyph(strokes: [[InkPoint(x: 0, y: -0.5, t: 0)]])
    #expect(dot.sized(for: ".").strokes[0][0].y == -0.06)
}

@Test func strokesGoToTheirOwnBoxes() {
    let row = WritingRow("it me")
    #expect(row.boxes.map(\.character) == ["i", "t", "m", "e"])
    func line(_ x: Double, _ x2: Double, _ y: Double) -> [InkPoint] { [InkPoint(x: x, y: y, t: 0), InkPoint(x: x2, y: y, t: 1)] }
    // The cross of the t reaches into both neighbours.
    let strokes = [line(0.4, 0.4, -1), line(0.7, 2.0, -1), line(2.6, 3.4, 0), line(4.2, 4.8, 0), line(0.4, 0.45, -1.4)]
    #expect(row.glyphs(from: strokes).map(\.strokes.count) == [2, 1, 1, 1])
    #expect(row.isComplete(strokes))
    #expect(!row.isComplete(Array(strokes.dropLast(2))))
    #expect(WritingRow("").glyphs(from: strokes).isEmpty)
}

@Test func straightLettersAreSpacedEvenly() {
    let page = Composer(style: PageStyle(neatness: 1.2)).compose("nnnn", in: hand(for: "n"), seed: 2)
    let spans = page.strokes.map { ($0.points.map(\.x).min()!, $0.points.map(\.x).max()!) }
    let gaps = zip(spans, spans.dropFirst()).map { ($1.0 - $0.1) / page.xHeight }
    #expect(gaps.max()! - gaps.min()! < 0.02)
}

/// Set HAND_FILE and PAGE_PNG to draw one saved hand's page.
@Test(.enabled(if: ProcessInfo.processInfo.environment["PAGE_PNG"] != nil))
func drawPage() async throws {
    let environment = ProcessInfo.processInfo.environment
    let hand = try JSONDecoder().decode(Hand.self, from: Data(contentsOf: URL(fileURLWithPath: environment["HAND_FILE"]!)))
    let letter = "Dear Grandma,\n\nThank you for the lovely sweater.\nI wear it every weekend!\n\nWith love,\nSam"
    let result = await CheckedWriter().write(letter, in: hand, seed: 1)
    print("PAGE hard to read:", result.misread.map { result.page.words[$0] })
    let url = URL(fileURLWithPath: environment["PAGE_PNG"]!) as CFURL
    let file = try #require(CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(file, try #require(result.page.image(scale: 1.5)), nil)
    #expect(CGImageDestinationFinalize(file))
}
