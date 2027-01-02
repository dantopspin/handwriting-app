import CryptoKit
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
    /// The name of the handwriting as it is now. Each letter remembers the one it was written with, so that it always looks the same.
    private(set) var newest = ""
    /// The file could not be read, and nothing was there to put in its place.
    var wasUnreadable = false
    var saveFailed = false

    private let file: URL
    /// Every handwriting that could be used for a letter, each in a file of its own. They are never changed.
    private let versions: URL
    /// The handwriting of letters from before each of them remembered its own.
    private var first: String?
    /// What is there can't be read right now, so nothing may be written over it.
    private var isLocked = false
    private let library = HandLibrary()

    init(folder: URL = .applicationSupportDirectory) {
        file = folder.appending(path: "letters.json")
        versions = folder.appending(path: "Handwriting")
        first = try? String(contentsOf: versions.appending(path: "first"), encoding: .utf8)
        // Before there was a box for each letter, a phrase was kept as one long row. That file is only ever read.
        if let data = try? Data(contentsOf: folder.appending(path: "words.json")), let rows = try? JSONDecoder().decode([String: [[InkPoint]]].self, from: data) {
            written = Dictionary(uniqueKeysWithValues: rows.map { ($0.key, WritingRow($0.key).glyphs(from: $0.value)) })
        }
        if FileManager.default.fileExists(atPath: file.path) { read() }
        newest = (try? Self.pack(written).name) ?? ""
        try? keepVersion()
    }

    private func read() {
        guard let data = try? Data(contentsOf: file) else { (isLocked, wasUnreadable) = (true, true); return }
        if let saved = try? JSONDecoder().decode([String: [Glyph]].self, from: data) { return written.merge(saved) { _, new in new } }
        // A damaged file is put aside and never written over.
        do {
            try FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appending(path: "letters-damaged-\(Int(Date.now.timeIntervalSince1970)).json"))
        } catch { isLocked = true }
        let kept = (try? FileManager.default.contentsOfDirectory(at: versions, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func day(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        let last = kept.sorted { day($0) > day($1) }.lazy.compactMap { try? JSONDecoder().decode([String: [Glyph]].self, from: Data(contentsOf: $0)) }.first
        if let last { written = last } else { wasUnreadable = true }
    }

    /// The same handwriting always gives the same file and the same name.
    private static func pack(_ written: [String: [Glyph]]) throws -> (data: Data, name: String) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(written)
        return (data, SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined())
    }

    private func url(of version: String) -> URL { versions.appending(path: version + ".json") }

    /// Keeps the handwriting as it is now, for the letters written with it.
    private func keepVersion() throws {
        guard isReady else { return }
        if !FileManager.default.fileExists(atPath: url(of: newest).path) {
            try FileManager.default.createDirectory(at: versions, withIntermediateDirectories: true)
            try Self.pack(written).data.write(to: url(of: newest), options: .atomic)
        }
        if first == nil {
            try newest.write(to: versions.appending(path: "first"), atomically: true, encoding: .utf8)
            first = newest
        }
    }

    var isReady: Bool { Self.basics.allSatisfy(isWritten) }
    var hasExtras: Bool { Self.extras.allSatisfy(isWritten) }
    func isWritten(_ phrase: String) -> Bool { written[phrase] != nil }

    /// What a letter remembers when it is written with this hand now.
    func version(for choice: HandChoice) -> String { choice == .mine ? newest : "" }

    /// Whether a letter would look different if it were written with this hand now.
    func isNew(_ choice: HandChoice, for letter: Letter) -> Bool {
        choice != letter.hand || choice == .mine && name(of: letter.handVersion) != newest
    }

    private func name(of version: String) -> String { version.isEmpty ? first ?? newest : version }

    /// The hand to write with: the newest one, or the one a letter was written with. Letters the user has not written yet come from a built-in hand.
    func hand(_ choice: HandChoice, version: String? = nil) async -> Hand {
        guard choice == .mine else { return await library.hand(choice) }
        let name = version.map(name) ?? newest
        let old = name == newest ? nil : await library.written(url(of: name))
        return Self.own(old ?? written).filled(from: await library.hand(.upright))
    }

    func hand(of letter: Letter) async -> Hand { await hand(letter.hand, version: letter.handVersion) }

    private static func own(_ written: [String: [Glyph]]) -> Hand {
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
        let before = written
        do {
            guard !isLocked else { throw CocoaError(.fileWriteNoPermission) }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            // First the one that is about to change, or the letters written with it would change too.
            try keepVersion()
            written[phrase] = glyphs
            let new = try Self.pack(written)
            try new.data.write(to: file, options: .atomic)
            newest = new.name
            saveFailed = false
        } catch {
            written = before
            saveFailed = true
            return
        }
        try? keepVersion()
    }
}

/// Reads hands from files once, away from the main thread.
actor HandLibrary {
    private var loaded: [HandChoice: Hand] = [:]
    private var old: [URL: [String: [Glyph]]] = [:]

    /// What the user wrote before, and has written again since.
    func written(_ file: URL) -> [String: [Glyph]]? {
        if let known = old[file] { return known }
        let saved = try? JSONDecoder().decode([String: [Glyph]].self, from: Data(contentsOf: file))
        old[file] = saved
        return saved
    }

    func hand(_ choice: HandChoice) -> Hand {
        if let hand = loaded[choice] { return hand }
        guard let url = Bundle.main.url(forResource: choice.rawValue, withExtension: "json"),
              let data = try? Data(contentsOf: url), let hand = try? Hand(file: data)
        else { return Hand() }
        loaded[choice] = hand
        return hand
    }
}
