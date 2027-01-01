import Foundation
import HandwritingEngine
import Observation

/// Every handwriting in the app: the built-in ones, and the user's own words saved on this iPhone.
@Observable
final class HandStore {
    /// These hold every small letter, the marks used most, and common letters more than once.
    static let basics = ["Dear", "Grandma", "Thanks!", "I love it", "With you.", "flowers", "big box", "jacket,", "quiz up"]
    static let extras = ["ABCE", "FHJKL", "MNOP", "QRSUV", "XYZ", "1234567", "890?", "it's a-ok"]

    /// One letter for each box of a phrase.
    private(set) var written: [String: [Glyph]] = [:]
    /// Changes when the user's handwriting does, so that pages redraw.
    private(set) var revision = 0
    var saveFailed = false

    private let file: URL
    private let library = HandLibrary()

    init(folder: URL = .applicationSupportDirectory) {
        file = folder.appending(path: "letters.json")
        // Before there was a box for each letter, a phrase was kept as one long row. That file is only ever read.
        if let data = try? Data(contentsOf: folder.appending(path: "words.json")), let rows = try? JSONDecoder().decode([String: [[InkPoint]]].self, from: data) {
            written = Dictionary(uniqueKeysWithValues: rows.map { ($0.key, WritingRow($0.key).glyphs(from: $0.value)) })
        }
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([String: [Glyph]].self, from: data) {
            written.merge(saved) { _, new in new }
        }
    }

    var isReady: Bool { Self.basics.allSatisfy(isWritten) }
    var hasExtras: Bool { Self.extras.allSatisfy(isWritten) }
    func isWritten(_ phrase: String) -> Bool { written[phrase] != nil }

    /// The hand to write with. Letters the user has not written yet come from a built-in hand.
    func hand(_ choice: HandChoice) async -> Hand {
        guard choice == .mine else { return await library.hand(choice) }
        return own.filled(from: await library.hand(.upright))
    }

    private var own: Hand {
        var versions: [Character: [Glyph]] = [:]
        for (phrase, glyphs) in written.sorted(by: { $0.key < $1.key }) {
            for (letter, glyph) in zip(phrase.filter { !$0.isWhitespace }, glyphs) where !glyph.isEmpty {
                versions[letter, default: []].append(glyph)
            }
        }
        var hand = Hand()
        for (character, glyphs) in versions { hand.replace(character, with: glyphs) }
        return hand
    }

    func keep(_ glyphs: [Glyph], for phrase: String) {
        let before = written[phrase]
        written[phrase] = glyphs
        revision += 1
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(written).write(to: file, options: .atomic)
            saveFailed = false
        } catch {
            written[phrase] = before
            saveFailed = true
        }
    }
}

/// Reads the built-in hands from the app once, away from the main thread.
actor HandLibrary {
    private var loaded: [HandChoice: Hand] = [:]

    func hand(_ choice: HandChoice) -> Hand {
        if let hand = loaded[choice] { return hand }
        guard let url = Bundle.main.url(forResource: choice.rawValue, withExtension: "json"),
              let data = try? Data(contentsOf: url), let hand = try? Hand(file: data)
        else { return Hand() }
        loaded[choice] = hand
        return hand
    }
}
