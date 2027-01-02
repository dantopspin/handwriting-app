import Foundation
import NaturalLanguage
import Vision

/// Writes a page, reads it back with Apple's on-device text recognition, and rewrites the words
/// that were misread. The reader makes mistakes of its own, so this is a safety net, not proof.
public struct CheckedWriter: Sendable {
    public struct Result: Sendable {
        public var page: Page
        /// Words the reader still got wrong, by their position in the text.
        public var misread: [Int]
        /// How often each word was rewritten. Composing with these gives the same page again.
        public var attempts: [Int: Int]
        /// False when the reader could not run, so nothing is known about the spelling.
        public var wasChecked: Bool
    }

    public var composer: Composer
    public var rounds: Int
    /// Longer pages are written but not read back: that would take minutes.
    public static let mostWords = 10_000

    public init(composer: Composer = Composer(), rounds: Int = 5) {
        self.composer = composer
        self.rounds = rounds
    }

    public func write(_ text: String, in hand: Hand, marks: [HandwritingEngine.Mark] = [], seed: UInt64) async -> Result {
        await write([.text(text)], in: hand, marks: marks, seed: seed)
    }

    /// Checks the words of the text and of tables. Formulas are not checked: the reader can't read them.
    @concurrent
    public func write(_ blocks: [Block], in hand: Hand, marks: [HandwritingEngine.Mark] = [], seed: UInt64) async -> Result {
        var attempts: [Int: Int] = [:]
        var tried: [Int: Int] = [:]
        var best: Result?
        var seen: Seen = []
        for round in 0..<max(1, rounds) {
            let page = composer.compose(blocks, in: hand, marks: marks, seed: seed, attempts: attempts)
            guard page.words.count <= Self.mostWords, let read = await Self.read(page, seen: &seen) else {
                return best ?? Result(page: page, misread: [], attempts: attempts, wasChecked: false)
            }
            let wrong = Self.misread(on: page, in: read)
            if wrong.count < best?.misread.count ?? .max { best = Result(page: page, misread: wrong, attempts: attempts, wasChecked: true) }
            if wrong.isEmpty || round == rounds - 1 || Task.isCancelled { break }

            // Several new versions of each doubtful word are read together, which is much
            // quicker than rewriting and reading the whole page for each version.
            let sheet = VersionSheet(words: wrong, from: tried, count: 5) { version in
                composer.compose(blocks, in: hand, marks: marks, seed: seed, attempts: attempts.merging(version) { $1 })
            }
            for word in wrong { tried[word, default: 0] += 5 }
            guard let found = await Self.read(sheet.page) else { break }
            for word in wrong {
                let good = sheet.cells.first { $0.word == word && $0.reads(page.words[word], in: found) }
                // With no readable version, try another one: next to other words it may read well.
                attempts[word] = good?.version ?? tried[word]
            }
        }
        return best!
    }

    /// The first check after opening the app loads Apple's reader, which takes a moment.
    /// Calling this early hides that.
    public static func warmUp() async {
        let line = PlacedStroke(points: [InkPoint(x: 40, y: 20, t: 0), InkPoint(x: 40, y: 80, t: 0.1)], word: 0, row: 0, start: 0, end: 0.1)
        _ = await read(Page(size: CGSize(width: 200, height: 100), xHeight: 30, strokes: [line], words: ["I"],
                            baselines: [80], lineSpacing: 100, missing: []))
    }

    /// A word that was read, and its middle on the page.
    struct Mark: Sendable {
        var text: String
        var middle: CGPoint
        /// Which part of the page it is on.
        var part = 0
    }

    /// Text recognition blocks its thread, so it gets a queue of its own. On Swift's shared
    /// threads, many checks at once would wait for each other forever.
    private static let queue = DispatchQueue(label: "HandwritingEngine.ReadBack", qos: .userInitiated)

    /// Parts already read, so that only what changed is read again.
    typealias Seen = [(ink: [[InkPoint]], marks: [Mark])]

    static func read(_ page: Page) async -> [Mark]? {
        var seen: Seen = []
        return await read(page, seen: &seen)
    }

    /// How many writing lines are read at once. Apple's reader shrinks very tall images until the words are too small to read.
    static let rows = 14

    static func read(_ page: Page, seen: inout Seen) async -> [Mark]? {
        let parts = page.parts(rows: rows)
        let known = seen, languages = languages(for: page.words)
        let found: [[Mark]?] = await withCheckedContinuation { continuation in
            queue.async {
                let answers = Answers(count: parts.count)
                DispatchQueue.concurrentPerform(iterations: parts.count) { index in
                    let ink = parts[index].page.strokes.map(\.points)
                    answers[index] = known.first { $0.ink == ink }?.marks ?? autoreleasepool { recognize(parts[index].page, languages: languages) }
                }
                continuation.resume(returning: answers.all)
            }
        }
        guard found.allSatisfy({ $0 != nil }) else { return nil }
        seen = zip(parts, found).map { ($0.page.strokes.map(\.points), $1!) }
        return zip(parts, found).flatMap { part, marks in
            marks!.map { Mark(text: $0.text, middle: CGPoint(x: $0.middle.x, y: $0.middle.y + part.top), part: part.number) }
        }
    }

    /// Collects answers from several threads.
    private final class Answers: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [[Mark]?]
        init(count: Int) { values = Array(repeating: nil, count: count) }
        var all: [[Mark]?] { lock.withLock { values } }
        subscript(index: Int) -> [Mark]? {
            get { lock.withLock { values[index] } }
            set { lock.withLock { values[index] = newValue } }
        }
    }

    /// The reader does best when it knows the language of the letter.
    static func languages(for words: [String]) -> [String] {
        let known: [NLLanguage: String] = [.english: "en-US", .german: "de-DE", .french: "fr-FR",
                                           .spanish: "es-ES", .italian: "it-IT", .portuguese: "pt-BR"]
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = Array(known.keys)
        recognizer.processString(words.joined(separator: " "))
        return [recognizer.dominantLanguage.flatMap { known[$0] } ?? "en-US"]
    }

    private static func recognize(_ page: Page, languages: [String]) -> [Mark]? {
        guard let image = page.readingImage(scale: 1.3) else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = languages
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return nil }
        return (request.results ?? [])
            .inReadingOrder(lineHeight: page.xHeight / page.size.height)
            .flatMap { line -> [Mark] in
                guard let best = line.topCandidates(1).first else { return [] }
                return best.string.split(separator: " ").map { word in
                    let box = (try? best.boundingBox(for: word.startIndex..<word.endIndex))?.boundingBox ?? line.boundingBox
                    return Mark(text: String(word), middle: CGPoint(x: box.midX * page.size.width, y: (1 - box.midY) * page.size.height))
                }
            }
    }

    /// Each part is compared only with its own words. Comparing all words of a long page with each other would fill the memory.
    static func misread(on page: Page, in read: [Mark]) -> [Int] {
        // A word on two lines is read as two words, and nobody could say which of them is wrong.
        let unsure = partsOfSums(page.words).union(page.turns.keys), marks = Dictionary(grouping: read, by: \.part)
        return page.readingOrder(rows: rows).flatMap { part, order in
            misread(order.map { page.words[$0] }, in: (marks[part] ?? []).map(\.text)).map { order[$0] }
        }.filter { !unsure.contains($0) }.sorted()
    }

    /// In "4x − 6 = 0" the reader often sees one word or none, whatever the writing looks like.
    /// Numbers and short names beside a sign are therefore not judged.
    static func partsOfSums(_ words: [String]) -> Set<Int> {
        func isSign(_ index: Int) -> Bool {
            words.indices.contains(index) && words[index].count == 1 && "+-−±×÷·*/=<>≤≥≠≈".contains(words[index])
        }
        return Set(words.indices.filter { index in
            (isSign(index - 1) || isSign(index + 1)) && !words[index].split { !$0.isLetter }.contains { $0.count > 2 }
        })
    }

    /// Positions of the words that do not appear, in order, in what was read. The page always has a
    /// full space between words and none inside them, so it is the reader's own mistake when it
    /// joins up to three words, or cuts one in two.
    static func misread(_ words: [String], in read: [String]) -> [Int] {
        let a = words.map(plain), b = read.map(plain)
        // Inside a joined word, a lone "I" looks just like an "l" or a "1".
        func alike(_ word: String) -> String { String(word.map { "l1".contains($0) ? "i" : $0 }) }
        /// Neighbours joined into one word, worked out once because a long page compares them millions of times.
        func joined(_ words: [String], _ count: Int) -> [Int?] {
            words.indices.map { start in
                guard start + count <= words.count, words[start..<start + count].allSatisfy({ !$0.isEmpty }) else { return nil }
                return number(alike(words[start..<start + count].joined()))
            }
        }
        var numbers: [String: Int] = [:]
        func number(_ word: String) -> Int {
            if let known = numbers[word] { return known }
            numbers[word] = numbers.count
            return numbers.count - 1
        }
        let oneA = a.map(number), oneB = b.map(number)
        let joinedA = [1, 2, 3].map { joined(a, $0) }, joinedB = [1, 2].map { joined(b, $0) }
        /// Whether the next `count` words were read as the next `pieces`.
        func matches(_ i: Int, _ count: Int, _ j: Int, _ pieces: Int) -> Bool {
            guard i < a.count, j < b.count else { return false }
            if count == 1, pieces == 1 { return oneA[i] == oneB[j] }
            guard let written = joinedA[count - 1][i], let seen = joinedB[pieces - 1][j] else { return false }
            return written == seen
        }
        let ways = [(1, 1), (2, 1), (3, 1), (1, 2)]
        var table = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in a.indices.reversed() {
            for j in b.indices.reversed() {
                table[i][j] = max(table[i + 1][j], table[i][j + 1])
                for (count, pieces) in ways where matches(i, count, j, pieces) {
                    table[i][j] = max(table[i][j], table[i + count][j + pieces] + count)
                }
            }
        }
        var wrong: [Int] = [], i = 0, j = 0
        while i < a.count {
            if let way = ways.first(where: { matches(i, $0.0, j, $0.1) && table[i][j] == table[i + $0.0][j + $0.1] + $0.0 }) {
                i += way.0; j += way.1
            } else if j < b.count, table[i][j + 1] == table[i][j] {
                j += 1
            } else {
                if !a[i].isEmpty { wrong.append(i) }
                i += 1
            }
        }
        return wrong
    }

    /// Capitals, accents and punctuation are ignored. A lone "I" is often read as "l", "1" or "|".
    static func plain(_ word: String) -> String {
        if ["I", "l", "1", "|", "i"].contains(word) { return "i" }
        // The reader does not know mathematical signs, so words with them are not judged.
        if word.contains(where: Signs.isSign) { return "" }
        return word.folding(options: .diacriticInsensitive, locale: nil).lowercased().replacingOccurrences(of: "œ", with: "oe")
            .replacingOccurrences(of: "æ", with: "ae").filter { $0.isLetter || $0.isNumber }
    }
}

/// Different versions of some words of a page, laid out in a grid to be read together.
struct VersionSheet {
    struct Cell {
        var word: Int
        var version: Int
        var frame: CGRect

        func reads(_ expected: String, in marks: [CheckedWriter.Mark]) -> Bool {
            let read = marks.filter { frame.contains($0.middle) }.sorted { $0.middle.x < $1.middle.x }.map(\.text)
            // A single "I" has special rules, so compare whole words and not joined pieces.
            return read.count == 1 && CheckedWriter.plain(read[0]) == CheckedWriter.plain(expected)
        }
    }

    private(set) var cells: [Cell] = []
    let page: Page

    init(words: [Int], from tried: [Int: Int], count: Int, compose: ([Int: Int]) -> Page) {
        var strokes: [PlacedStroke] = []
        var size = CGSize(width: 1000, height: 0)
        var xHeight = 30.0
        // Only the ink of these words is kept: five whole copies of a long page would fill the memory.
        let wanted = Set(words)
        let versions = (1...count).map { step in
            let page = compose(Dictionary(uniqueKeysWithValues: words.map { ($0, tried[$0, default: 0] + step) }))
            return (ink: Dictionary(grouping: page.strokes.filter { wanted.contains($0.word) }, by: \.word), xHeight: page.xHeight, words: page.words)
        }
        var y = 0.0, row = 0
        for word in words {
            var x = 40.0
            let height = versions[0].xHeight * 5
            for (step, page) in versions.enumerated() {
                let ink = page.ink[word] ?? []
                guard let left = ink.joined(\.x).min(), let right = ink.joined(\.x).max(),
                      let top = ink.joined(\.y).min() else { continue }
                xHeight = page.xHeight
                if x > 40, x + right - left > size.width - 40 { x = 40; y += height; row += 1 }
                let move = (x: x - left, y: y + page.xHeight - top)
                strokes += ink.map { stroke in
                    var stroke = stroke
                    stroke.row = row
                    stroke.points = stroke.points.map { InkPoint(x: $0.x + move.x, y: $0.y + move.y, t: $0.t) }
                    return stroke
                }
                let gap = page.xHeight * 1.5
                cells.append(Cell(word: word, version: tried[word, default: 0] + step + 1,
                                  frame: CGRect(x: x - gap / 2, y: y, width: right - left + gap, height: height)))
                x += right - left + gap * 2
            }
            y += height
            row += 1
        }
        size.height = max(y, 100)
        page = Page(size: size, xHeight: xHeight, strokes: strokes, words: versions[0].words, baselines: [], lineSpacing: 0, missing: [])
    }
}

private extension [VNRecognizedTextObservation] {
    /// From top to bottom, and from left to right on each line: cells of a table are found one by one.
    func inReadingOrder(lineHeight: Double) -> [VNRecognizedTextObservation] {
        var lines: [[VNRecognizedTextObservation]] = []
        for found in sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
            if let first = lines.last?.first, first.boundingBox.midY - found.boundingBox.midY < lineHeight {
                lines[lines.count - 1].append(found)
            } else {
                lines.append([found])
            }
        }
        return lines.flatMap { $0.sorted { $0.boundingBox.minX < $1.boundingBox.minX } }
    }
}

extension Page {
    /// The words of each part, from left to right on each line. In a table, that is not the order of the text.
    /// Words without any ink are left out: this hand has none of their letters, so there is nothing to read.
    func readingOrder(rows: Int) -> [(part: Int, words: [Int])] {
        var places: [Int: (row: Int, x: Double)] = [:]
        for stroke in strokes where stroke.word != PlacedStroke.noWord {
            let x = stroke.points.map(\.x).min() ?? 0
            if let known = places[stroke.word] {
                // A long word counts where it begins.
                if stroke.row == known.row { places[stroke.word] = (known.row, min(x, known.x)) }
            } else { places[stroke.word] = (stroke.row, x) }
        }
        return Dictionary(grouping: places) { $0.value.row / rows }.sorted { $0.key < $1.key }.map { part, places in
            (part, places.sorted { ($0.value.row, $0.value.x) < ($1.value.row, $1.value.x) }.map(\.key))
        }
    }

    /// The page cut between writing lines into shorter pages.
    func parts(rows: Int) -> [(number: Int, top: Double, page: Page)] {
        // Lines of tables and underlines are not read.
        let strokes = strokes.filter { $0.word != PlacedStroke.noWord }
        guard let last = strokes.map(\.row).max(), last >= rows else { return [(0, 0, self)] }
        return Dictionary(grouping: strokes) { $0.row / rows }.sorted { $0.key < $1.key }.map { number, strokes in
            let ys = strokes.joined(\.y), top = ys.min()! - xHeight, bottom = ys.max()! + xHeight
            var part = self
            part.size.height = bottom - top
            part.strokes = strokes.map { stroke in
                var stroke = stroke
                stroke.points = stroke.points.map { InkPoint(x: $0.x, y: $0.y - top, t: $0.t) }
                return stroke
            }
            return (number, top, part)
        }
    }
}

private extension [PlacedStroke] {
    func joined(_ value: (InkPoint) -> Double) -> [Double] { flatMap { $0.points.map(value) } }
}
