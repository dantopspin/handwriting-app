import Foundation
import HandwritingEngine
import Observation

/// The words written so far, which one comes next, and saving them on this iPhone.
@Observable
final class HandModel {
    static let letter = "Dear Grandma,\n\nThank you for the lovely sweater.\nI wear it every weekend!\n\nWith love,\nSam"
    /// Together these hold every character of the letter, and the common ones more than once.
    static let phrases = ["Dear", "Grandma", "Thanks!", "I love it", "With you.", "flowers", "weekend", "Sam,"]

    /// Pen strokes for each phrase, in the units of its `WritingRow`.
    private(set) var written: [String: [[InkPoint]]] = [:]
    var current = HandModel.phrases[0]
    var isShowingPage = false
    var saveFailed = false

    /// Letters from the first version of this app, used until the words replace them.
    private let singleLetters: Hand
    private let file: URL

    init(folder: URL = .applicationSupportDirectory) {
        file = folder.appending(path: "words.json")
        singleLetters = Self.load(Hand.self, from: folder.appending(path: "hand.json")) ?? Hand()
        written = Self.load([String: [[InkPoint]]].self, from: file) ?? [:]
        if isDone { isShowingPage = true } else { moveOn() }
    }

    var doneCount: Int { Self.phrases.count(where: isWritten) }
    var isDone: Bool { doneCount == Self.phrases.count }
    /// Whether there is a letter for everything on the page, from words or from single letters.
    var canWritePage: Bool {
        let hand = hand
        return Hand.characters(neededFor: Self.letter).allSatisfy { !hand.versions(of: $0).isEmpty }
    }

    func isWritten(_ phrase: String) -> Bool { written[phrase] != nil }

    var hand: Hand {
        var versions: [Character: [Glyph]] = [:]
        for phrase in Self.phrases {
            guard let strokes = written[phrase] else { continue }
            let row = WritingRow(phrase)
            for (box, glyph) in zip(row.boxes, row.glyphs(from: strokes)) where !glyph.isEmpty {
                versions[box.character, default: []].append(glyph)
            }
        }
        var hand = singleLetters
        for (character, glyphs) in versions { hand.replace(character, with: glyphs) }
        return hand
    }

    /// Keeps the words and moves to the next ones that are still missing, or to the page.
    func keep(_ strokes: [[InkPoint]]) {
        written[current] = strokes
        save()
        if isDone { isShowingPage = true } else { moveOn() }
    }

    private func moveOn() {
        let start = Self.phrases.firstIndex(of: current) ?? 0
        let order = Self.phrases[start...] + Self.phrases[..<start]
        if let next = order.first(where: { !isWritten($0) }) { current = next }
    }

    private static func load<Value: Decodable>(_ type: Value.Type, from file: URL) -> Value? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(written).write(to: file, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}
