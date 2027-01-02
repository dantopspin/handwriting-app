import Foundation
import HandwritingEngine
import Testing
@testable import Escritoire

@MainActor struct HandStoreTests {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    var letters: URL { folder.appending(path: "letters.json") }

    private func glyphs(_ phrase: String, height: Double) -> [Glyph] {
        phrase.filter { !$0.isWhitespace }.map { _ in Glyph(strokes: [[InkPoint(x: 0, y: 0, t: 0), InkPoint(x: 0.5, y: -height, t: 0.1)]]) }
    }

    private func written(height: Double = 1) -> HandStore {
        let hands = HandStore(folder: folder)
        for phrase in HandStore.basics { hands.keep(glyphs(phrase, height: height), for: phrase) }
        return hands
    }

    private func letter(_ hands: HandStore) -> Letter { Letter(occasion: .everyday, hand: .mine, handVersion: hands.version(for: .mine), text: "Dear Dad") }

    @Test func aLetterKeepsItsHandwriting() async {
        let hands = written(), old = letter(hands), before = await hands.hand(of: old)
        hands.keep(glyphs("Dear", height: 2), for: "Dear")
        #expect(await hands.hand(of: old) == before)
        #expect(await hands.hand(.mine) != before)
        #expect(hands.isNew(.mine, for: old))
        // Also after a new start.
        let again = HandStore(folder: folder)
        #expect(await again.hand(of: old) == before)
        // "Rewrite" takes the newest.
        old.take(.mine, from: again)
        #expect(await again.hand(of: old) != before)
        #expect(!again.isNew(.mine, for: old))
    }

    /// Letters from before handwritings were kept do not say which one they have.
    @Test func lettersFromBeforeTheUpdateStayTheSame() async throws {
        _ = written()
        let today = try Data(contentsOf: letters)
        try FileManager.default.removeItem(at: folder.appending(path: "Handwriting"))
        try today.write(to: letters)
        let hands = HandStore(folder: folder), old = Letter(occasion: .everyday, hand: .mine, handVersion: "", text: "Dear Dad")
        let before = await hands.hand(of: old)
        #expect(!hands.isNew(.mine, for: old))
        hands.keep(glyphs("Dear", height: 2), for: "Dear")
        hands.keep(glyphs("Dear", height: 3), for: "Dear")
        #expect(await hands.hand(of: old) == before)
        #expect(await HandStore(folder: folder).hand(of: old) == before)
    }

    @Test func aDamagedFileIsPutAsideAndReplacedByTheLastGoodOne() throws {
        let good = written().written
        try Data("{ damaged".utf8).write(to: letters)
        let hands = HandStore(folder: folder)
        #expect(hands.written == good && !hands.wasUnreadable)
        let aside = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("letters-damaged") }
        #expect(try aside.map { try String(contentsOf: folder.appending(path: $0), encoding: .utf8) } == ["{ damaged"])
    }

    @Test func aDamagedFileWithNothingToReplaceItIsSaid() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{ damaged".utf8).write(to: letters)
        let hands = HandStore(folder: folder)
        #expect(hands.wasUnreadable && hands.written.isEmpty)
        hands.keep(glyphs("Dear", height: 1), for: "Dear")
        #expect(!hands.saveFailed)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).contains { $0.hasPrefix("letters-damaged") })
    }

    /// A file that is there but can't be read now is never written over.
    @Test func anUnreadableFileIsLeftAlone() throws {
        let good = written().written
        let data = try Data(contentsOf: letters)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: letters.path)
        let hands = HandStore(folder: folder)
        #expect(hands.written == good)
        hands.keep(glyphs("Dear", height: 2), for: "Dear")
        #expect(hands.saveFailed && hands.written == good)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: letters.path)
        #expect(try Data(contentsOf: letters) == data)
    }

    @Test func whatCouldNotBeSavedIsNotKept() throws {
        let hands = written(), good = hands.written, name = hands.newest
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        hands.keep(glyphs("Dear", height: 2), for: "Dear")
        #expect(hands.saveFailed && hands.written == good && hands.newest == name)
    }

    @Test func aLostHandwritingIsSaid() async throws {
        let hands = written(), old = letter(hands), source = old.source
        hands.keep(glyphs("Dear", height: 2), for: "Dear")
        #expect(await !hands.isLost(old))
        #expect(await !old.drawing(with: hands).isInAnotherHand)
        try FileManager.default.removeItem(at: folder.appending(path: "Handwriting/\(old.handVersion).json"))
        let again = HandStore(folder: folder)
        #expect(await again.isLost(old))
        #expect(await old.drawing(with: again).isInAnotherHand)
        // Looking at it changes nothing. Only "Rewrite" takes the newest.
        #expect(old.source == source)
        old.take(.mine, from: again)
        #expect(await !again.isLost(old))
    }

    /// The name of a handwriting is there before its file is, when there is no room for the file.
    @Test func aCopyThatFailedIsMadeLater() async throws {
        let hands = written(), versions = folder.appending(path: "Handwriting")
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: versions.path)
        hands.keep(glyphs("Dear", height: 2), for: "Dear")
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: versions.path)
        let again = HandStore(folder: folder)
        #expect(again.newest == hands.newest && again.written == hands.written)
        #expect(FileManager.default.fileExists(atPath: versions.appending(path: again.newest + ".json").path))
    }

    @Test func undoAndCardsFollowTheHandwriting() {
        let hands = written(), letter = letter(hands), before = letter.version, source = letter.source
        hands.keep(glyphs("Dear", height: 2), for: "Dear")
        letter.take(.mine, from: hands)
        #expect(letter.version != before && letter.source != source)
        #expect(letter.card(for: "Mum", insteadOf: "Dad", number: 0).handVersion == letter.handVersion)
        letter.version = before
        #expect(letter.source == source)
    }

    /// Sending waits for the drawing only when the drawing changes.
    @Test func inkAndPlainPaperNeedNoNewDrawing() {
        let letter = Letter(occasion: .everyday, hand: .easy, handVersion: "", text: "Hi"), source = letter.source
        letter.ink = .red
        #expect(letter.source == source)
        letter.pen = letter.pen == .gel ? .pencil : .gel
        #expect(letter.source != source)
    }
}
