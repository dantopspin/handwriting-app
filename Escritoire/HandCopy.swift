import Foundation
import HandwritingEngine

/// Somebody's handwriting in a file, to keep it somewhere safe or to take it to another device.
nonisolated struct HandCopy: Codable, Equatable, Identifiable, Sendable {
    enum Problem: Error { case unreadable, newer }

    private static let usual = "penery-handwriting", latest = 1

    private var kind = usual
    private var format = latest
    var saved: Date
    /// One letter for each box of a phrase.
    var written: [String: [Glyph]]

    var id: Date { saved }

    static var fileName: String { String(localized: "My handwriting") }

    /// iOS leaves the file it saved lying in the app. A handwriting somebody deleted must not be there any more.
    static func removeOldFiles(in folder: URL = .temporaryDirectory) {
        let files = FileManager.default
        for place in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            for file in (try? files.contentsOfDirectory(at: place, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "json" && file.lastPathComponent.hasPrefix(fileName) {
                try? files.removeItem(at: file)
            }
        }
    }

    init(written: [String: [Glyph]], saved: Date = .now) {
        (self.written, self.saved) = (written, saved)
    }

    var data: Data {
        get throws {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = .sortedKeys
            return try encoder.encode(self)
        }
    }

    /// The file can come from anywhere, so nothing in it is believed before it was looked at.
    init(data: Data) throws {
        struct Head: Decodable { var kind: String, format: Int }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let head = try? decoder.decode(Head.self, from: data), head.kind == Self.usual else { throw Problem.unreadable }
        guard head.format <= Self.latest else { throw Problem.newer }
        guard var copy = try? decoder.decode(Self.self, from: data) else { throw Problem.unreadable }
        copy.written = copy.written.filter { HandStore.basics.contains($0.key) || HandStore.extras.contains($0.key) }
        let isWhole = HandStore.basics.allSatisfy { copy.written[$0] != nil } && copy.written.allSatisfy { phrase, glyphs in
            glyphs.count == phrase.count(where: { !$0.isWhitespace }) && glyphs.allSatisfy { glyph in
                // A box is about 3 letters wide and 4 high. Nobody writes far outside it.
                glyph.strokes.allSatisfy { !$0.isEmpty && $0.allSatisfy { abs($0.x) < 100 && abs($0.y) < 100 && abs($0.t) < 1_000_000 } }
            }
        }
        guard isWhole, copy.written.values.joined().contains(where: { !$0.isEmpty }) else { throw Problem.unreadable }
        self = copy
    }

    @concurrent static func read(_ url: URL) async throws -> HandCopy {
        let isOpen = url.startAccessingSecurityScopedResource()
        defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
        // A whole handwriting is far smaller.
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 30_000_000, let data = try? Data(contentsOf: url) else { throw Problem.unreadable }
        return try HandCopy(data: data)
    }
}
