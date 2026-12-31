import Foundation
import HandwritingEngine
import Observation

/// The letters written so far, which one comes next, and saving them on this iPhone.
@Observable
final class HandModel {
    static let letter = "Dear Grandma,\n\nThank you for the lovely sweater.\nI wear it every weekend!\n\nWith love,\nSam"

    let characters = Hand.characters(neededFor: HandModel.letter)
    private(set) var hand = Hand()
    /// 0 while writing each letter the first time, 1 for the second time.
    private(set) var version = 0
    var current: Character
    var isShowingPage = false
    var saveFailed = false

    private let file: URL

    init(file: URL = .applicationSupportDirectory.appending(path: "hand.json")) {
        self.file = file
        current = characters[0]
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(Hand.self, from: data) {
            hand = saved
        }
        if isDone { isShowingPage = true } else { moveOn() }
    }

    var doneCount: Int { characters.count(where: isWritten) }
    var isDone: Bool { doneCount == characters.count }
    var hasSecondVersions: Bool { characters.allSatisfy { hand.versions(of: $0).count > 1 } }

    func isWritten(_ character: Character) -> Bool { hand.versions(of: character).count > version }

    func glyph(for character: Character) -> Glyph? {
        isWritten(character) ? hand.versions(of: character)[version] : nil
    }

    /// Keeps the letter and moves to the next one that is still missing, or to the page.
    func keep(_ glyph: Glyph) {
        hand.set(glyph, for: current, version: version)
        save()
        if isDone { isShowingPage = true } else { moveOn() }
    }

    func edit(version: Int) {
        self.version = version
        current = characters[0]
        moveOn()
        isShowingPage = false
    }

    private func moveOn() {
        let start = characters.firstIndex(of: current) ?? 0
        let order = characters[start...] + characters[..<start]
        if let next = order.first(where: { !isWritten($0) }) { current = next }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(hand).write(to: file, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}

extension Character {
    /// How to ask for this character: "a small g", "a capital D", "a comma".
    var spokenName: String {
        switch self {
        case ",": "a comma"
        case ".": "a full stop"
        case "!": "an exclamation mark"
        default: isUppercase ? "a capital \(self)" : "a small \(self)"
        }
    }
}
