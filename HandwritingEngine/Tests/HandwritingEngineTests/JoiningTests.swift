import Foundation
import ImageIO
import Testing
@testable import HandwritingEngine

/// Set JOIN_FILES (hands, separated by colons) and JOIN_OUT (a folder) to draw joined-up pages.
@Test(.enabled(if: ProcessInfo.processInfo.environment["JOIN_FILES"] != nil))
func drawJoinedPages() async throws {
    let environment = ProcessInfo.processInfo.environment
    let text = environment["JOIN_TEXT"]?.replacingOccurrences(of: "|", with: "\n") ?? "Thank you for the lovely sweater. I wear it every\nweekend, quick brown foxes jump over a lazy dog."
    let checked = environment["JOIN_CHECK"] != nil
    let seed = UInt64(environment["JOIN_SEED"] ?? "1")!
    for path in environment["JOIN_FILES"]!.split(separator: ":") {
        let name = path.split(separator: "/").last!.dropLast(5)
        let hand = try JSONDecoder().decode(Hand.self, from: Data(contentsOf: URL(fileURLWithPath: String(path))))
        for joined in environment["JOIN_ONLY"] != nil ? [true] : [false, true] {
            let style = PageStyle(margin: checked ? 96 : 30, smallestXHeight: 23, lineHeight: 3.6, minimumHeight: checked ? 1180 : 200, isJoined: joined)
            let composer = Composer(style: style)
            var page = composer.compose(text, in: hand, seed: seed)
            if checked {
                let first = await CheckedWriter(composer: composer, rounds: 1).write(text, in: hand, seed: seed)
                let result = await CheckedWriter(composer: composer).write(text, in: hand, seed: seed)
                page = result.page
                // Words that are read, but with another accent.
                let read = Set((await CheckedWriter.read(page) ?? []).map { $0.text.lowercased().filter(\.isLetter) })
                let accents = page.words.map { $0.lowercased().filter(\.isLetter) }.filter { $0.contains { !$0.isASCII } }
                print("ACCENT \(name) joined=\(joined) \(accents.filter { !read.contains($0) }) of \(accents.count)")
                print("JOIN \(name) joined=\(joined) wrong at first \(first.misread.count), left \(result.misread.map { page.words[$0] }) of \(page.words.count), \(page.strokes.count) strokes, \(page.duration) s")
            }
            let url = URL(fileURLWithPath: "\(environment["JOIN_OUT"]!)/\(name)-\(joined ? "joined" : "plain").png") as CFURL
            let file = try #require(CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(file, try #require(page.image(scale: checked ? 1.6 : 1.4)), nil)
            #expect(CGImageDestinationFinalize(file))
        }
    }
}

private func curve(_ points: [(Double, Double)]) -> [InkPoint] {
    points.enumerated().map { InkPoint(x: $1.0, y: $1.1, t: Double($0) * 0.05) }
}

/// "u" with a lead-in from the line, and "v" that ends high on the right.
private let joinableHand = Hand(glyphs: [
    "u": [Glyph(strokes: [curve([(0, 0), (0.1, -0.4), (0.25, -0.9), (0.3, -0.3), (0.5, 0), (0.7, -0.4), (0.75, -0.9), (0.8, -0.2), (0.95, 0)])])],
    "v": [Glyph(strokes: [curve([(0, -0.95), (0.15, -0.5), (0.3, 0), (0.45, -0.5), (0.6, -0.95), (0.75, -0.9)])])],
    "i": [Glyph(strokes: [curve([(0, 0), (0.1, -0.4), (0.25, -0.9), (0.27, -0.4), (0.3, -0.05), (0.45, 0)]), curve([(0.3, -1.4), (0.31, -1.4)])])],
])

@Test func joinedWordsAreOneLineAndDotsComeLast() {
    let page = Composer(style: PageStyle(isJoined: true)).compose("uiu", in: joinableHand)
    #expect(page.strokes.count == 2)
    #expect(page.strokes[1].points.allSatisfy { $0.y < page.baselines[0] - page.xHeight })
    #expect(Composer().compose("uiu", in: joinableHand).strokes.count == 4)
}

@Test func timeNeverRunsBackwardsInAJoinedWord() {
    for stroke in Composer(style: PageStyle(isJoined: true)).compose("uvi viu", in: joinableHand).strokes {
        #expect(zip(stroke.points, stroke.points.dropFirst()).allSatisfy { $0.t <= $1.t })
    }
}

@Test func highLettersJoinStraightAcross() {
    let page = Composer(style: PageStyle(neatness: 1, isJoined: true)).compose("vi", in: joinableHand)
    let points = page.strokes[0].points.map { ($0.x, (($0.y - page.baselines[0]) / page.xHeight)) }
    // Between the end of the "v" and the stem of the "i" the pen stays off the writing line.
    let end = points.lastIndex { $0.1 < -0.85 }!, start = points.firstIndex { $0.1 < -0.85 && $0.0 > points[0].0 + 10 }!
    #expect(points[start...end].allSatisfy { $0.1 < -0.4 })
}

@Test func thePenLiftsBeforeATallStem() {
    var hand = joinableHand
    hand.set(Glyph(strokes: [curve([(0, -1.9), (0, -1), (0, 0), (0.1, -0.7), (0.4, -0.8), (0.5, 0)])]), for: "h", version: 0)
    #expect(Composer(style: PageStyle(isJoined: true)).compose("uhu", in: hand).strokes.count == 2)
}

@Test func aWordThatStaysUnreadableIsWrittenWithSeparateLetters() {
    let composer = Composer(style: PageStyle(isJoined: true))
    #expect(composer.compose("uiu uiu", in: joinableHand, attempts: [0: 2, 1: 3]).strokes.filter { $0.word == 0 }.count == 2)
    #expect(composer.compose("uiu uiu", in: joinableHand, attempts: [0: 2, 1: 3]).strokes.filter { $0.word == 1 }.count == 4)
}

@Test func accentsAreBuiltFromTheHandsOwnMarks() {
    var hand = joinableHand
    let acute = curve([(0.2, -1.5), (0.4, -1.9)])
    hand.set(Glyph(strokes: [curve([(0, -0.5), (0.4, -0.9), (0.2, 0), (0.6, -0.1)]), acute]), for: "é", version: 0)
    let built = hand.versions(of: "í")
    #expect(built.count == 1 && built[0].strokes.count == 2) // The dot made room for the accent.
    #expect(built[0].strokes[1].allSatisfy { $0.y < -1 })
    #expect(hand.versions(of: "î").isEmpty) // No circumflex to borrow.
    #expect(Composer(style: PageStyle(isJoined: true)).compose("uíu", in: hand).strokes.count == 2)
}

@Test func theReaderLearnsTheLanguage() {
    #expect(CheckedWriter.languages(for: ["Vielen", "Dank", "für", "den", "schönen", "Pullover"]) == ["de-DE"])
    #expect(CheckedWriter.languages(for: ["Thank", "you", "for", "the", "lovely", "sweater"]) == ["en-US"])
    #expect(CheckedWriter.plain("Schön!") == "schon" && CheckedWriter.plain("sœur") == "soeur")
}

@Test func nothingTucksUnderAnApostrophe() {
    var hand = joinableHand
    hand.set(Glyph(strokes: [curve([(0, -1.6), (0, -1.3)])]), for: "'", version: 0)
    for joined in [false, true] {
        let strokes = Composer(style: PageStyle(neatness: 1.2, isJoined: joined)).compose("u'u", in: hand).strokes.map { $0.points.map(\.x) }
        #expect(strokes[0].max()! < strokes[1].min()! && strokes[1].max()! < strokes[2].min()!)
    }
}

/// Hands made from open fonts.
struct FontHandTests {
    static let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../Escritoire/Hands")

    static func fontHands() throws -> [(name: String, hand: Hand)] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).compactMap { file in
            guard file.pathExtension == "json" else { return nil }
            let hand = try Hand(file: Data(contentsOf: file))
            return hand.spacing == nil ? nil : (file.deletingPathExtension().lastPathComponent, hand)
        }
    }

    @Test func everyHandHasEveryCharacter() throws {
        let hands = try Self.fontHands()
        #expect(hands.count == 42)
        let needed = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.,;:!?'\"()-+=/%&@#€$£*áéíóúàèìòùâêîôûäëïöüñçãõåÁÉÍÓÚÀÈÌÒÙÂÊÎÔÛÄËÏÖÜÑÇÃÕßœŒ«»„¿¡°½²×"
        for (name, hand) in hands {
            for character in needed { #expect(!hand.versions(of: character).isEmpty, "\(name) has no \(character)") }
            // The dots of an umlaut are easily lost.
            for character in "äëïöüÄÖÜ" { #expect(hand.versions(of: character)[0].strokes.count >= 3, "\(name) \(character)") }
            for character in "ij!?:;" { #expect(hand.versions(of: character)[0].strokes.count >= 2, "\(name) \(character)") }
        }
    }

    @Test func everyHandWritesMathsAndTables() throws {
        let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        let style = PageStyle(margin: 70, largestXHeight: 27, smallestXHeight: 27)
        for (name, hand) in try Self.fontHands() {
            for sign in "×÷±−·≤≥≠≈°√π∞∫Σ→αβγδεθλμσφωΔΩ½¼¾²³₂⁻" {
                #expect(!hand.versions(of: sign).isEmpty, "\(name) has no \(sign)")
                for glyph in hand.versions(of: sign) {
                    #expect(glyph.maxX - glyph.minX < 3.2 && glyph.top > -3.4 && glyph.bottom < 1.6, "\(name) \(sign) \(glyph.minX) \(glyph.maxX) \(glyph.top) \(glyph.bottom)")
                }
            }
            let page = Composer(style: style).compose([
                .formula(Formula(typed: "(a+b+c+d+e+f+g+h+i+j+k+l+m+n+o+p+q+r+s)/(2abcdefgh) = √(1+2+3+4+5+6+7+8+9+10+11+12+13+14+15)")),
                .table(Table(rows: [days, days])),
            ], in: hand, seed: 2)
            let right = page.strokes.flatMap(\.points).map(\.x).max() ?? 0
            #expect(right < 1000 - 70 + 0.7 * 27, "\(name) \(right)")
            #expect(page.missing.isEmpty, "\(name) \(page.missing)")
        }
    }

    @Test func lettersOfAJoinedHandTouch() throws {
        for (name, hand) in try Self.fontHands() where hand.spacing?.isJoined == true {
            let word = Composer().compose("ene", in: hand).strokes.map(\.points)
            // Every stroke can be reached from the first one without a gap.
            var reached: Set = [0], isGrowing = true
            while isGrowing {
                let more = word.indices.filter { index in
                    !reached.contains(index) && reached.contains { other in
                        word[index].contains { a in word[other].contains { hypot($0.x - a.x, $0.y - a.y) < 11 } }
                    }
                }
                reached.formUnion(more)
                isGrowing = !more.isEmpty
            }
            #expect(reached.count == word.count, "\(name)")
        }
    }
}
