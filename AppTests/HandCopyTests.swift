import Foundation
import HandwritingEngine
import SwiftData
import Testing
@testable import Escritoire

@MainActor struct HandCopyTests {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    var versions: URL { folder.appending(path: "Handwriting") }

    private func glyphs(_ phrase: String, height: Double) -> [Glyph] {
        phrase.filter { !$0.isWhitespace }.map { _ in Glyph(strokes: [[InkPoint(x: 0, y: 0, t: 0), InkPoint(x: 0.5, y: -height, t: 0.1)]]) }
    }

    private func written(height: Double = 1, in folder: URL? = nil) -> HandStore {
        let hands = HandStore(folder: folder ?? self.folder)
        for phrase in HandStore.basics { hands.keep(glyphs(phrase, height: height), for: phrase) }
        return hands
    }

    private func context() throws -> ModelContext {
        ModelContext(try ModelContainer(for: Letter.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
    }

    private func letter(_ hands: HandStore) -> Letter { Letter(occasion: .everyday, hand: .mine, handVersion: hands.version(for: .mine), text: "Dear Dad") }

    @Test func aCopyComesBackOnAnotherDevice() async throws {
        let here = written(height: 1.3), file = folder.appending(path: "My handwriting.json")
        try HandCopy(written: here.written).data.write(to: file)
        let copy = try await HandCopy.read(file)
        let there = HandStore(folder: folder.appending(path: "there"))
        there.use(copy)
        #expect(there.isReady && there.written == here.written && there.newest == here.newest)
        #expect(HandStore(folder: folder.appending(path: "there")).written == here.written)
    }

    @Test func whatIOSLeavesBehindIsRemoved() throws {
        let place = folder.appending(path: "some place"), left = place.appending(path: HandCopy.fileName + ".json"), other = place.appending(path: "Other.json")
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        for file in [left, other] { try Data("x".utf8).write(to: file) }
        HandCopy.removeOldFiles(in: folder)
        #expect(!FileManager.default.fileExists(atPath: left.path) && FileManager.default.fileExists(atPath: other.path))
    }

    @Test func lettersStayWhenAnotherHandwritingIsUsed() async throws {
        let hands = written(), old = letter(hands), before = await hands.hand(of: old)
        hands.keep(glyphs("ABCE", height: 1), for: "ABCE")
        hands.use(HandCopy(written: written(height: 2, in: folder.appending(path: "other")).written))
        #expect(!hands.saveFailed && !hands.isWritten("ABCE"))
        #expect(await hands.hand(of: old) == before)
        #expect(await hands.hand(.mine) != before)
    }

    @Test func badFilesAreRefused() async throws {
        let good = HandCopy(written: written().written), text = try #require(String(data: good.data, encoding: .utf8))
        #expect(throws: HandCopy.Problem.unreadable) { try HandCopy(data: Data()) }
        #expect(throws: HandCopy.Problem.unreadable) { try HandCopy(data: Data(text.dropLast(9).utf8)) }
        #expect(throws: HandCopy.Problem.unreadable) { try HandCopy(data: JSONEncoder().encode(good.written)) }
        #expect(throws: HandCopy.Problem.newer) { try HandCopy(data: Data(text.replacing("\"format\":1", with: "\"format\":2").utf8)) }
        func refuses(_ edit: (inout [String: [Glyph]]) -> Void) throws {
            var written = good.written
            edit(&written)
            let data = try HandCopy(written: written).data
            #expect(throws: HandCopy.Problem.unreadable) { try HandCopy(data: data) }
        }
        try refuses { $0["Dear"] = nil }
        try refuses { $0["Dear"]?.removeLast() }
        try refuses { $0["Dear"]?[0] = Glyph(strokes: [[InkPoint(x: 1e9, y: 0, t: 0)]]) }
        try refuses { for phrase in $0.keys { $0[phrase] = $0[phrase]?.map { _ in Glyph(strokes: []) } } }
        // Phrases this app does not know are left out.
        var more = good
        more.written["Something else"] = glyphs("a", height: 1)
        #expect(try HandCopy(data: more.data).written == good.written)
        await #expect(throws: HandCopy.Problem.unreadable) { try await HandCopy.read(folder.appending(path: "nothing.json")) }
    }

    @Test func whatCouldNotBeSavedChangesNothing() throws {
        let hands = written(), good = hands.written
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        hands.use(HandCopy(written: good.mapValues { $0.map { Glyph(strokes: $0.strokes.map { $0.map { InkPoint(x: $0.x, y: $0.y * 2, t: $0.t) } }) } }))
        #expect(hands.saveFailed && hands.written == good)
        #expect(throws: (any Error).self) { try hands.delete() }
        #expect(hands.written == good && HandStore(folder: folder).written == good)
    }

    @Test func aDeletedHandwritingStaysOnlyForItsLetters() async throws {
        let hands = written(), context = try context(), unused = hands.newest
        hands.keep(glyphs("Dear", height: 2), for: "Dear")
        let old = letter(hands), before = await hands.hand(of: old)
        context.insert(old)
        try context.save()
        try hands.delete()
        #expect(!hands.isReady && hands.written.isEmpty)
        await hands.removeDeleted(in: context)
        func isThere(_ name: String) -> Bool { FileManager.default.fileExists(atPath: versions.appending(path: name + ".json").path) }
        #expect(!isThere(unused) && isThere(old.handVersion))
        // Also after a new start, and with a new handwriting.
        let again = HandStore(folder: folder)
        #expect(again.written.isEmpty)
        #expect(await again.hand(of: old) == before)
        #expect(await !again.isLost(old))
        for phrase in HandStore.basics { again.keep(glyphs(phrase, height: 3), for: phrase) }
        await again.removeDeleted(in: context)
        #expect(await again.hand(of: old) == before)
        // The last letter takes it along, and the new one stays.
        context.delete(old)
        try context.save()
        await again.removeDeleted(in: context)
        #expect(!isThere(old.handVersion) && isThere(again.newest) && again.isReady)
    }

    /// Letters from before each of them remembered its handwriting.
    @Test func deletingKeepsTheFirstHandwritingForOldLetters() async throws {
        let hands = written(), context = try context(), old = Letter(occasion: .everyday, hand: .mine, handVersion: "", text: "Dear Dad")
        context.insert(old)
        let before = await hands.hand(of: old)
        try hands.delete()
        await hands.removeDeleted(in: context)
        #expect(await HandStore(folder: folder).hand(of: old) == before)
        context.delete(old)
        try context.save()
        await hands.removeDeleted(in: context)
        #expect(try FileManager.default.contentsOfDirectory(atPath: versions.path).isEmpty)
    }

    @Test func aCopyOfADeletedHandwritingIsNotDeletedAgain() async throws {
        let hands = written(), copy = HandCopy(written: hands.written)
        try hands.delete()
        hands.use(copy)
        await hands.removeDeleted(in: try context())
        let again = HandStore(folder: folder)
        #expect(again.isReady && again.newest == hands.newest)
        #expect(FileManager.default.fileExists(atPath: versions.appending(path: hands.newest + ".json").path))
        #expect(!FileManager.default.fileExists(atPath: versions.appending(path: "deleted").path))
    }
}
