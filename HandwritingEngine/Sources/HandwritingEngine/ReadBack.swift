import Foundation
import Vision

/// Writes a page, reads it back with Apple's on-device text recognition, and rewrites the words
/// that were misread. The reader makes mistakes of its own, so this is a safety net, not proof.
public struct CheckedWriter: Sendable {
    public struct Result: Sendable {
        public var page: Page
        /// Words the reader still got wrong, by their position in the text.
        public var misread: [Int]
        /// False when the reader could not run, so nothing is known about the spelling.
        public var wasChecked: Bool
    }

    public var composer: Composer
    public var rounds: Int

    public init(composer: Composer = Composer(), rounds: Int = 5) {
        self.composer = composer
        self.rounds = rounds
    }

    @concurrent
    public func write(_ text: String, in hand: Hand, seed: UInt64) async -> Result {
        var attempts: [Int: Int] = [:]
        var best: Result?
        for _ in 0..<max(1, rounds) {
            let page = composer.compose(text, in: hand, seed: seed, attempts: attempts)
            guard let read = await Self.read(page) else {
                return best ?? Result(page: page, misread: [], wasChecked: false)
            }
            let wrong = Self.misread(page.words, in: read)
            if wrong.count < best?.misread.count ?? .max { best = Result(page: page, misread: wrong, wasChecked: true) }
            if wrong.isEmpty || Task.isCancelled { break }
            for word in wrong { attempts[word, default: 0] += 1 }
        }
        return best!
    }

    /// Text recognition blocks its thread, so it gets a queue of its own. On Swift's shared
    /// threads, many checks at once would wait for each other forever.
    private static let queue = DispatchQueue(label: "HandwritingEngine.ReadBack", qos: .userInitiated)

    static func read(_ page: Page) async -> [String]? {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: recognize(page)) }
        }
    }

    private static func recognize(_ page: Page) -> [String]? {
        guard let image = page.image(scale: 1.3) else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return nil }
        return (request.results ?? [])
            .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
            .flatMap { ($0.topCandidates(1).first?.string ?? "").split(separator: " ").map(String.init) }
    }

    /// Positions of the words that do not appear, in order, in what was read.
    static func misread(_ words: [String], in read: [String]) -> [Int] {
        let a = words.map(plain), b = read.map(plain)
        var table = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in a.indices.reversed() {
            for j in b.indices.reversed() {
                table[i][j] = a[i] == b[j] ? table[i + 1][j + 1] + 1 : max(table[i + 1][j], table[i][j + 1])
            }
        }
        var wrong: [Int] = [], i = 0, j = 0
        while i < a.count {
            if j < b.count, a[i] == b[j] { i += 1; j += 1 }
            else if j < b.count, table[i][j + 1] >= table[i + 1][j] { j += 1 }
            else { if !a[i].isEmpty { wrong.append(i) }; i += 1 }
        }
        return wrong
    }

    /// Capitals and punctuation are ignored. A lone "I" is often read as "l", "1" or "|".
    private static func plain(_ word: String) -> String {
        if ["I", "l", "1", "|", "i"].contains(word) { return "i" }
        return word.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
