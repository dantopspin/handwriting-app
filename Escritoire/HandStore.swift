import CryptoKit
import Foundation
import HandwritingEngine
import Observation
import SwiftData

/// Every handwriting in the app: the built-in ones, and the user's own words saved on this iPhone.
@Observable
final class HandStore {
    /// These hold every small letter, the marks used most, and common letters more than once.
    nonisolated static let basics = ["Dear", "Grandma", "Thanks!", "I love it", "With you.", "flowers", "big box", "jacket,", "quiz up"]
    nonisolated static let extras = ["ABCE", "FHJKL", "MNOP", "QRSUV", "XYZ", "1234567", "890?", "it's a-ok"]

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
    /// From before there was a box for each letter.
    private let oldFile: URL
    /// The names of handwritings that were deleted. Each goes when no letter is written with it any more.
    private let deletedList: URL

    init(folder: URL = .applicationSupportDirectory) {
        oldFile = folder.appending(path: "words.json")
        deletedList = folder.appending(path: "Handwriting/deleted")
        file = folder.appending(path: "letters.json")
        versions = folder.appending(path: "Handwriting")
        first = try? String(contentsOf: versions.appending(path: "first"), encoding: .utf8)
        // Before there was a box for each letter, a phrase was kept as one long row. That file is only ever read.
        if let data = try? Data(contentsOf: oldFile), let rows = try? JSONDecoder().decode([String: [[InkPoint]]].self, from: data) {
            written = Dictionary(uniqueKeysWithValues: rows.map { ($0.key, WritingRow($0.key).glyphs(from: $0.value)) })
        }
        if FileManager.default.fileExists(atPath: file.path) { read() }
        newest = (try? Self.pack(written).name) ?? ""
        try? keepVersion()
    }

    private func read() {
        if let data = try? Data(contentsOf: file) {
            if let saved = try? JSONDecoder().decode([String: [Glyph]].self, from: data) { return written.merge(saved) { _, new in new } }
            // A damaged file is put aside and never written over.
            let aside = file.deletingLastPathComponent().appending(path: "letters-damaged-\(Int(Date.now.timeIntervalSince1970)).json")
            do { try FileManager.default.moveItem(at: file, to: aside) } catch { isLocked = true }
        } else { isLocked = true }
        // The last one that was kept is the same, unless the damage came in between.
        if let last = try? String(contentsOf: versions.appending(path: "last"), encoding: .utf8),
           let kept = try? JSONDecoder().decode([String: [Glyph]].self, from: Data(contentsOf: url(of: last))) { written = kept } else { wasUnreadable = true }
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
        guard isReady, !isLocked else { return }
        if !FileManager.default.fileExists(atPath: url(of: newest).path) {
            try FileManager.default.createDirectory(at: versions, withIntermediateDirectories: true)
            try Self.pack(written).data.write(to: url(of: newest), options: .atomic)
        }
        try newest.write(to: versions.appending(path: "last"), atomically: true, encoding: .utf8)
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

    /// Whether the handwriting of a letter can't be found. Then it is shown in the newest one, and says so.
    func isLost(_ letter: Letter) async -> Bool {
        guard letter.hand == .mine else { return false }
        let name = name(of: letter.handVersion)
        guard name != newest else { return false }
        return await library.written(url(of: name)) == nil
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
        var next = written
        next[phrase] = glyphs
        save(next)
    }

    private func save(_ next: [String: [Glyph]]) {
        let before = written
        do {
            guard !isLocked else { throw CocoaError(.fileWriteNoPermission) }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            // First the one that is about to change, or the letters written with it would change too.
            try keepVersion()
            written = next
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

    // MARK: A copy in a file

    /// Takes the place of the handwriting there is. Letters keep the one they were written with.
    func use(_ copy: HandCopy) {
        save(copy.written)
        // Or phrases that are not in the copy would come back from it.
        if !saveFailed { try? FileManager.default.removeItem(at: oldFile) }
    }

    /// To look at a copy before it is used.
    func hand(of copy: HandCopy) async -> Hand { Self.own(copy.written).filled(from: await library.hand(.upright)) }

    // MARK: Deleting

    private var deleted: Set<String> { Set((try? String(contentsOf: deletedList, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []) }

    private func setDeleted(_ names: Set<String>) throws {
        if names.isEmpty { try? FileManager.default.removeItem(at: deletedList) } else { try names.sorted().joined(separator: "\n").write(to: deletedList, atomically: true, encoding: .utf8) }
    }

    /// Nothing new can be written with it. What letters need of it stays until `removeDeleted`.
    func delete() throws {
        try keepVersion()
        let files = FileManager.default, folder = file.deletingLastPathComponent()
        let kept = ((try? files.contentsOfDirectory(atPath: versions.path)) ?? []).filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }
        if !kept.isEmpty { try setDeleted(deleted.union(kept)) }
        let others = try files.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("letters-damaged") }.map { folder.appending(path: $0) }
        for gone in [file, oldFile, versions.appending(path: "last")] + others where files.fileExists(atPath: gone.path) { try files.removeItem(at: gone) }
        written = [:]
        newest = (try? Self.pack(written).name) ?? ""
        (isLocked, saveFailed, wasUnreadable) = (false, false, false)
    }

    /// Not while a letter is open: it may still go back to one of these.
    func removeDeleted(in context: ModelContext) async {
        guard !deleted.isEmpty, let letters = try? context.fetch(FetchDescriptor<Letter>()) else { return }
        await removeDeleted(besides: Set(letters.filter { $0.hand == .mine }.map { name(of: $0.handVersion) }))
    }

    private func removeDeleted(besides used: Set<String>) async {
        let all = deleted, unused = all.subtracting(used).subtracting([newest])
        for name in unused {
            try? FileManager.default.removeItem(at: url(of: name))
            await library.forget(url(of: name))
        }
        if let old = first, unused.contains(old) {
            try? FileManager.default.removeItem(at: versions.appending(path: "first"))
            first = nil
        }
        // What is written with again was not deleted, and what couldn't be removed is tried the next time.
        let left = all.subtracting([newest]).filter { FileManager.default.fileExists(atPath: url(of: $0).path) }
        if left != all { try? setDeleted(left) }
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

    func forget(_ file: URL) { old[file] = nil }

    func hand(_ choice: HandChoice) -> Hand {
        if let hand = loaded[choice] { return hand }
        guard let url = Bundle.main.url(forResource: choice.rawValue, withExtension: "json"),
              let data = try? Data(contentsOf: url), let hand = try? Hand(file: data)
        else { return Hand() }
        loaded[choice] = hand
        return hand
    }
}
